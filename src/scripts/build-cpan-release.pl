#!/usr/bin/env perl

use v5.42;
use strict;
use warnings;

use Archive::Tar ();
use CPAN::Meta::Validator ();
use Config qw(%Config);
use Cwd qw(getcwd);
use File::Path qw(remove_tree);
use File::Spec ();
use File::Temp qw(tempdir);
use FindBin qw($Bin);
use JSON::PP qw(decode_json);

my $repo_root = File::Spec->rel2abs(File::Spec->catdir($Bin, '..', '..'));
chdir $repo_root or die "Cannot chdir to $repo_root: $!";

my $version = _module_version('src/lib/Azure/SDK.pm');
my $dist = "Azure-SDK-$version";
my $tarball = "$dist.tar.gz";
my $make = _make_command();

print "Building CPAN release for $dist\n";
print "Using make command: $make\n";

_remove_release_artifacts($dist);
_run('Generate Makefile', $^X, 'Makefile.PL');
_run('Run packaged unit tests', $make, 'test');
_run('Generate MANIFEST', $make, 'manifest');
_run('Run distribution tests', $make, 'disttest');
_run('Build release tarball', $make, 'dist');

unlink "$dist.tar";
my @modules = _inspect_tarball($dist, $tarball, $version);
_install_and_load($dist, $tarball, $make, @modules);

print "Release tarball ready: $tarball\n";

sub _run {
    my ($label, @command) = @_;
    print "\n==> $label\n";
    print '+ ', join(' ', @command), "\n";

    system @command;
    my $exit = $? >> 8;
    die "$label failed with exit code $exit\n" if $exit != 0;
}

sub _module_version {
    my ($path) = @_;
    open my $fh, '<', $path or die "Cannot read $path: $!";

    while (my $line = <$fh>) {
        return $1 if $line =~ /\Aclass\s+Azure::SDK\s+([0-9._]+)\s*\{/;
        return $1 if $line =~ /\A\s*our\s+\$VERSION\s*=\s*['"]([0-9._]+)['"]\s*;/;
    }

    die "Cannot find Azure::SDK version in $path\n";
}

sub _make_command {
    return $ENV{MAKE} if defined $ENV{MAKE} && length $ENV{MAKE};
    return $Config{make} if defined $Config{make} && length $Config{make};

    for my $candidate (qw(gmake dmake nmake make)) {
        return $candidate if _command_exists($candidate);
    }

    die "Cannot find a make command; set MAKE to gmake, dmake, nmake, or make\n";
}

sub _command_exists {
    my ($command) = @_;
    my @extensions = $^O eq 'MSWin32'
        ? split /;/, ($ENV{PATHEXT} // '.COM;.EXE;.BAT;.CMD')
        : ('');

    for my $dir (File::Spec->path) {
        for my $extension (@extensions) {
            my $path = File::Spec->catfile($dir, $command . $extension);
            return 1 if -f $path;
        }
    }

    return 0;
}

sub _remove_release_artifacts {
    my ($dist) = @_;
    unlink 'MANIFEST', 'README', "$dist.tar", "$dist.tar.gz";
    remove_tree($dist) if -d $dist;
}

sub _inspect_tarball {
    my ($dist, $tarball, $version) = @_;
    die "Expected $tarball to exist\n" unless -f $tarball;

    my $tar = Archive::Tar->new;
    $tar->read($tarball, 1) or die "Cannot read $tarball\n";

    my @files = $tar->list_files;
    my %has = map { $_ => 1 } @files;

    for my $required (
        "$dist/Makefile.PL",
        "$dist/META.json",
        "$dist/META.yml",
        "$dist/MANIFEST",
        "$dist/LICENSE",
        "$dist/README",
        "$dist/Changes",
        "$dist/cpanfile",
        "$dist/src/lib/Azure/SDK.pm",
        "$dist/src/lib/Azure/SDK.pod",
    ) {
        die "Release tarball is missing $required\n" unless $has{$required};
    }

    # Allowlist: anything not matched here is a repository-only or generated file.
    my @unexpected = grep {
        !m{\A\Q$dist\E/(?:
            (?:Changes|cpanfile|LICENSE|Makefile\.PL|MANIFEST|MANIFEST\.SKIP|META\.json|META\.yml|README)\z|
            src/lib/Azure/SDK(?:/[A-Za-z0-9_/]+)?\.(?:pm|pod)\z|
            tests/unit/[a-z0-9-]+\.t\z|
            tests/fixtures/(?:app-configuration|blob|queue|table)/[a-z0-9-]+\.(?:json|xml|mime)\z|
            examples/[a-z0-9-]+\.pl\z
        )}x
    } @files;

    die "Unexpected files in release tarball:\n" . join("\n", @unexpected) . "\n"
        if @unexpected;

    print "Tarball contents match the release allowlist (" . scalar(@files) . " entries).\n";

    my $readme = $tar->get_content("$dist/README");
    die "Release tarball $dist/README is empty or malformed\n"
        unless defined $readme && $readme =~ /Azure::SDK - /;

    my @modules = sort map {
        (my $module = $_) =~ s{\A\Q$dist\E/src/lib/}{};
        $module =~ s{\.pm\z}{};
        $module =~ s{/}{::}gr;
    } grep { m{\A\Q$dist\E/src/lib/.+\.pm\z} } @files;

    _verify_metadata_provides($tar, $dist, $version, \%has, \@modules);

    return @modules;
}

sub _verify_metadata_provides {
    my ($tar, $dist, $version, $has, $modules) = @_;

    my $meta_json_text = $tar->get_content("$dist/META.json");
    die "Cannot read $dist/META.json from tarball\n"
        unless defined $meta_json_text && length $meta_json_text;

    my $meta = decode_json($meta_json_text);
    my $validator = CPAN::Meta::Validator->new($meta);
    die "Invalid $dist/META.json:\n" . join("\n", $validator->errors) . "\n"
        unless $validator->is_valid;

    die "META.json version mismatch: expected $version, got " . ($meta->{version} // '<undef>') . "\n"
        unless defined $meta->{version} && $meta->{version} eq $version;

    my $expected_status = $version =~ /_/ ? 'unstable' : 'stable';
    die "META.json release_status mismatch: expected $expected_status, got "
        . ($meta->{release_status} // '<undef>') . "\n"
        unless defined $meta->{release_status} && $meta->{release_status} eq $expected_status;

    my $provides = $meta->{provides};
    die "META.json is missing a provides map\n"
        unless ref($provides) eq 'HASH' && keys %{$provides};

    my %expected = map {
        my $file = 'src/lib/' . ($_ =~ s{::}{/}gr) . '.pm';
        $_ => $file;
    } @{$modules};

    my @missing = grep { !exists $provides->{$_} } sort keys %expected;
    die "META.json provides is missing packaged modules:\n" . join("\n", @missing) . "\n"
        if @missing;

    my @extra = grep { !exists $expected{$_} } sort keys %{$provides};
    die "META.json provides lists unexpected modules:\n" . join("\n", @extra) . "\n"
        if @extra;

    for my $module (sort keys %expected) {
        my $entry = $provides->{$module};
        die "META.json provides entry for $module is not a hash\n"
            unless ref($entry) eq 'HASH';

        my $expected_file = $expected{$module};
        die "META.json provides file mismatch for $module: expected $expected_file, got "
            . ($entry->{file} // '<undef>') . "\n"
            unless defined $entry->{file} && $entry->{file} eq $expected_file;

        die "META.json provides file $expected_file is missing from tarball\n"
            unless $has->{"$dist/$expected_file"};

        die "META.json provides version mismatch for $module: expected $version, got "
            . ($entry->{version} // '<undef>') . "\n"
            unless defined $entry->{version} && $entry->{version} eq $version;
    }

    my $meta_yml_text = $tar->get_content("$dist/META.yml");
    die "META.yml is missing provides section\n"
        unless defined $meta_yml_text && $meta_yml_text =~ /^provides:\s*$/m;

    for my $module (sort keys %expected) {
        die "META.yml provides is missing $module\n"
            unless $meta_yml_text =~ /^\s{2}\Q$module\E:\s*$/m;
    }

    print 'META.json and META.yml provides cover all ' . scalar(@{$modules}) . " packaged modules.\n";
}

sub _install_and_load {
    my ($dist, $tarball, $make, @modules) = @_;
    my $repo = getcwd();
    my $work = tempdir('azure-sdk-install-XXXXXX', TMPDIR => 1, CLEANUP => 1);
    my $prefix = File::Spec->catdir($work, 'prefix');
    my $lib = File::Spec->catdir($prefix, 'lib', 'perl5');

    chdir $work or die "Cannot chdir to $work: $!";
    Archive::Tar->extract_archive(File::Spec->catfile($repo, $tarball), 1)
        or die "Cannot extract $tarball: " . Archive::Tar->error . "\n";
    chdir $dist or die "Cannot chdir to extracted $dist: $!";

    _run('Configure extracted release', $^X, 'Makefile.PL', "INSTALL_BASE=$prefix");
    _run('Install into empty library', $make, 'install');

    my $landing_pod = File::Spec->catfile($lib, 'Azure', 'SDK.pod');
    die "Installed library is missing $landing_pod\n" unless -f $landing_pod;

    my $loader = File::Spec->catfile($work, 'load-modules.pl');
    open my $fh, '>', $loader or die "Cannot write $loader: $!";
    print {$fh} <<'PERL';
use v5.42;
my $lib = shift @ARGV;
for my $module (@ARGV) {
    (my $file = "$module.pm") =~ s{::}{/}g;
    require $file;
    die "$module loaded from $INC{$file}, not $lib\n" unless index($INC{$file}, $lib) == 0;
}
say 'Loaded ' . scalar(@ARGV) . " installed modules from $lib";
PERL
    close $fh or die "Cannot close $loader: $!";

    chdir $work or die "Cannot chdir to $work: $!";
    _run('Load installed modules', $^X, "-I$lib", $loader, $lib, @modules);
    chdir $repo or die "Cannot chdir to $repo: $!";
}