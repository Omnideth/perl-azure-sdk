package SasTestSupport;

use v5.36;

use Digest::SHA qw(hmac_sha256);
use Exporter qw(import);
use IPC::Open3 qw(open3);
use MIME::Base64 qw(decode_base64 encode_base64);
use POSIX qw(strftime);
use Scalar::Util qw(blessed);
use Symbol qw(gensym);
use URI::Escape qw(uri_escape uri_unescape);

our @EXPORT_OK = qw(
    assert_keyless_environment assert_sas_redacted issue_account_sas issue_service_sas
    run_keyless_child sas_error_status
);

sub assert_keyless_environment () {
    die 'Owner credentials reached the SAS process'
        if grep { /(?:connectionstring|accountkey|sharedaccess|storage_key)/i
            || $ENV{$_} =~ /(?:AccountKey|SharedAccessSignature)=/i } keys %ENV;
}

sub assert_sas_redacted ($observed, @tokens) {
    my @signatures = map { /(?:\A|&)sig=([^&]+)/ ? ($1, uri_unescape($1)) : () } @tokens;
    die 'SAS redaction check has no signatures' unless @signatures;
    my @views = blessed($observed) && $observed->isa('Azure::SDK::Core::Error')
        ? ($observed->to_string, values $observed->as_hashref->%*)
        : ("$observed");
    for my $view (grep { defined } @views) {
        die "SAS disclosure detected\n" if grep { index($view, $_) >= 0 } @signatures;
    }
    return;
}

sub issue_account_sas ($account_name, $account_key, $service,
    $start_offset = -300, $expiry_offset = 3600, $protocol = 'https,http',
    $permissions = 'r', $resource_types = 'o') {
    die 'Unknown account SAS service' unless $service =~ /\A[bqt]\z/;
    my $start = strftime('%Y-%m-%dT%H:%M:%SZ', gmtime(time + $start_offset));
    my $expiry = strftime('%Y-%m-%dT%H:%M:%SZ', gmtime(time + $expiry_offset));
    my $version = '2022-11-02';
    my $to_sign = join "\n", $account_name, $permissions, $service, $resource_types,
        $start, $expiry, '', $protocol, $version, '', '';
    my $signature = uri_escape(encode_base64(hmac_sha256($to_sign, decode_base64($account_key)), ''));
    my $token = join '&', "sv=$version", "ss=$service", "srt=$resource_types",
        "sp=$permissions", "st=$start", "se=$expiry", 'spr=' . uri_escape($protocol),
        "sig=$signature";
    return ($token, $signature);
}

# Blob tokens are container-scoped (sr=c); Table tokens carry tn.
sub issue_service_sas ($service, $account_name, $account_key, $resource, $permissions,
    $start_offset = -300, $expiry_offset = 3600) {
    my $start = strftime('%Y-%m-%dT%H:%M:%SZ', gmtime(time + $start_offset));
    my $expiry = strftime('%Y-%m-%dT%H:%M:%SZ', gmtime(time + $expiry_offset));
    my $version = '2022-11-02';
    my $protocol = 'https,http';
    my ($to_sign, @scope);
    if ($service eq 'b') {
        $to_sign = join "\n", $permissions, $start, $expiry, "/blob/$account_name/$resource",
            '', '', $protocol, $version, 'c', '', '', '', '', '', '', '';
        @scope = ('sr=c');
    }
    elsif ($service eq 'q') {
        $to_sign = join "\n", $permissions, $start, $expiry, "/queue/$account_name/$resource",
            '', '', $protocol, $version;
    }
    elsif ($service eq 't') {
        $to_sign = join "\n", $permissions, $start, $expiry,
            "/table/$account_name/" . lc $resource, '', '', $protocol, $version, '', '', '', '';
        @scope = ("tn=$resource");
    }
    else {
        die 'Unknown service SAS service';
    }
    my $signature = uri_escape(encode_base64(hmac_sha256($to_sign, decode_base64($account_key)), ''));
    my $token = join '&', "sv=$version", @scope, "st=$start", "se=$expiry",
        "sp=$permissions", 'spr=' . uri_escape($protocol), "sig=$signature";
    return ($token, $signature);
}

sub run_keyless_child ($endpoint, $token, @resource_args) {
    my $stderr = gensym;
    my ($exit_code, $child_stdout, $child_stderr);
    {
        local %ENV = %ENV;
        for my $name (keys %ENV) {
            delete $ENV{$name}
                if $name =~ /(?:connectionstring|accountkey|sharedaccess|storage_key)/i
                || $ENV{$name} =~ /(?:AccountKey|SharedAccessSignature)=/i;
        }
        $ENV{AZURE_SDK_SAS_CHILD} = 1;
        my $pid = open3(my $stdin, my $stdout, $stderr, $^X, $0);
        print {$stdin} join "\n", $endpoint, $token, @resource_args, '';
        close $stdin;
        local $/;
        $child_stdout = <$stdout> // '';
        $child_stderr = <$stderr> // '';
        waitpid $pid, 0;
        $exit_code = $? >> 8;
    }
    return ($exit_code, $child_stdout, $child_stderr);
}

sub sas_error_status ($error) {
    return blessed($error) && $error->isa('Azure::SDK::Core::Error')
        ? ($error->status // 0) : 0;
}

1;