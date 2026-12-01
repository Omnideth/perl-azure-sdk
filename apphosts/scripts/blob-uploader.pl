#!/usr/bin/env perl

use v5.36;

use FindBin qw($Bin);
use File::Spec ();

our $ConfiguredSdkPath;
our $ResolvedSdkPath;

BEGIN {
    $ConfiguredSdkPath = $ENV{AZURE_SDK_MODULE_PATH} // '../../src/lib';
    $ResolvedSdkPath   = File::Spec->file_name_is_absolute($ConfiguredSdkPath)
        ? $ConfiguredSdkPath
        : File::Spec->rel2abs( $ConfiguredSdkPath, $Bin );

    require lib;
    lib->import($ResolvedSdkPath);
}

use Cwd qw(abs_path);
use File::Basename qw(basename);
use Getopt::Long qw(GetOptionsFromArray);
use Scalar::Util qw(blessed);

use Azure::SDK::Storage::Blobs;

use constant DEFAULT_CONTAINER => 'phase3-files';
use constant DEFAULT_MAX_BYTES => 1024 * 1024;

sub usage () {
    return <<'USAGE';
Usage: blob-uploader.pl --file <path-under-data> [options]
  --data-root <directory>  Data boundary (default: repository data directory)
  --container <name>       Blob container (default: phase3-files)
  --blob <name>            Blob name (default: source basename)
  --no-overwrite           Fail when the Blob already exists
Environment:
    AZURE_SDK_BLOB_MAX_PRINT_BYTES  Maximum file size (default: 1 MiB)
    BLOBS_CONNECTIONSTRING         Preferred Blob connection string
    ConnectionStrings__blobs       Fallback Blob connection string
USAGE
}

sub content_type_for ($name) {
    my ($extension) = $name =~ /\.([^.\/\\]+)\z/;
    return 'application/octet-stream' unless defined $extension;

    my %types = (
        csv  => 'text/csv',
        htm  => 'text/html',
        html => 'text/html',
        json => 'application/json',
        md   => 'text/markdown',
        pdf  => 'application/pdf',
        txt  => 'text/plain',
        xml  => 'application/xml',
    );

    return $types{ lc $extension } // 'application/octet-stream';
}

sub safe_field ($value) {
    $value //= '<none>';
    $value =~ s/[\x00-\x1f\x7f]/?/g;
    return $value;
}

sub resolve_source ( $data_root, $input, $canonicalize = \&abs_path ) {
    die "--data-root must name an existing directory\n"
        unless defined $data_root && -d $data_root;
    die "--file is required\n"
        unless defined $input && length $input;
    die "--file must be relative to --data-root\n"
        if File::Spec->file_name_is_absolute($input);

    my @parts = File::Spec->splitdir($input);
    die "--file must not contain a parent-directory segment\n"
        if grep { $_ eq '..' } @parts;

    my $root = $canonicalize->($data_root);
    die "Unable to resolve --data-root\n"
        unless defined $root;

    my $candidate = File::Spec->catfile( $root, @parts );
    die "Source file does not exist\n"
        unless -e $candidate;
    die "Source path must name a regular file\n"
        unless -f $candidate;

    my $source = $canonicalize->($candidate);
    die "Unable to resolve source file\n"
        unless defined $source;

    my $comparison_root   = File::Spec->canonpath($root);
    my $comparison_source = File::Spec->canonpath($source);
    if ( $^O eq 'MSWin32' ) {
        $comparison_root   = lc $comparison_root;
        $comparison_source = lc $comparison_source;
    }

    my $separator = substr( File::Spec->catfile( 'a', 'b' ), 1, 1 );
    die "Source file resolves outside --data-root\n"
        unless index( $comparison_source, $comparison_root . $separator ) == 0;

    return $source;
}

sub run (%options) {
    my $args = $options{args} // \@ARGV;
    my $env  = $options{env}  // \%ENV;
    my $out  = $options{stdout} // *STDOUT;
    my $err  = $options{stderr} // *STDERR;

    my $file;
    my $data_root = File::Spec->rel2abs( '../../data', $Bin );
    my $container = DEFAULT_CONTAINER;
    my $blob;
    my $overwrite = 1;
    my $max_bytes = $options{max_bytes}
        // $env->{AZURE_SDK_BLOB_MAX_PRINT_BYTES}
        // DEFAULT_MAX_BYTES;

    my $parsed = GetOptionsFromArray(
        $args,
        'file=s'       => \$file,
        'data-root=s'  => \$data_root,
        'container=s'  => \$container,
        'blob=s'       => \$blob,
        'overwrite!'   => \$overwrite,
    );

    unless ($parsed && !@{$args}) {
        print {$err} usage();
        return 2;
    }

    my $connection_string = $env->{BLOBS_CONNECTIONSTRING}
        // $env->{'ConnectionStrings__blobs'};
    unless ( defined $connection_string && length $connection_string ) {
        print {$err} "No Blob connection string in the environment.\n";
        return 2;
    }

    unless ( defined $max_bytes && $max_bytes =~ /\A[0-9]+\z/ && $max_bytes > 0 ) {
        print {$err} "AZURE_SDK_BLOB_MAX_PRINT_BYTES must be a positive integer.\n";
        return 2;
    }

    my $source = eval {
        resolve_source( $data_root, $file, $options{canonicalize} // \&abs_path );
    };
    if ( my $error = $@ ) {
        print {$err} $error;
        return 2;
    }

    my $size = -s $source;
    if ( !defined $size || $size > $max_bytes ) {
        print {$err} "Source file exceeds --max-bytes.\n";
        return 2;
    }

    open my $handle, '<:raw', $source or do {
        print {$err} "Unable to read source file.\n";
        return 1;
    };
    my $body = eval {
        local $/;
        my $bytes = <$handle>;
        return $bytes // '';
    };
    my $read_error = $@;
    my $closed     = close $handle;
    if ( $read_error || !$closed ) {
        print {$err} "Unable to finish reading source file.\n";
        return 1;
    }

    $blob //= basename($source);

    my $factory = $options{client_factory}
        // sub ($value) {
            return Azure::SDK::Storage::Blobs->new(connection_string => $value);
        };

    my $response = eval {
        my $client = $factory->($connection_string);
        $client->create_container($container, if_not_exists => 1);
        $client->upload_blob(
            $container,
            $blob,
            $body,
            content_type => content_type_for($blob),
            overwrite    => $overwrite,
        );
    };
    if ( my $error = $@ ) {
        my $message = blessed($error) && $error->can('to_string')
            ? $error->to_string
            : 'Blob upload failed';
        print {$err} "$message\n";
        return 1;
    }

    unless ( defined $response && $response->status == 201 ) {
        print {$err} "Blob upload was not confirmed by the service.\n";
        return 1;
    }

    my $etag = $response->header('etag');
    unless ( defined $etag && length $etag ) {
        print {$err} "Blob upload response did not include an ETag.\n";
        return 1;
    }

    $etag = safe_field($etag);
    print {$out} 'container=' . safe_field($container) . "\n";
    print {$out} 'blob=' . safe_field($blob) . "\n";
    print {$out} "bytes=$size\n";
    print {$out} "etag=$etag\n";
    return 0;
}

exit run() unless caller;

1;