use v5.36;

package AppConfigurationTestSupport;

use Exporter 'import';
use Scalar::Util qw(blessed);

our @EXPORT_OK = qw(run_app_configuration_test);

sub run_app_configuration_test ($connection_string, $callback) {
    my $completed = eval { $callback->(); 1 };
    return if $completed;

    my $error = $@;
    die $error unless blessed($error) && $error->isa('Azure::SDK::Core::Error');

    my $detail = $error->to_string;
    if (($error->status // 0) == 599) {
        my $body = $error->log_safe->{body};
        $detail .= " detail=$body" if defined $body && length $body;
    }

    my @secrets = ($connection_string);
    for my $segment (split /;/, $connection_string) {
        push @secrets, $1
            if $segment =~ /\A\s*(?:Id|Secret)\s*=(.+)\z/i;
    }
    for my $secret (sort { length($b) <=> length($a) } @secrets) {
        $detail =~ s/\Q$secret\E/[REDACTED]/g;
    }
    $detail =~ s/(Credential|Signature|Secret)=([^&;\s]+)/$1=[REDACTED]/gi;
    $detail =~ s{(https?://)[^/\s]*\@}{${1}[REDACTED]\@}gi;
    $detail = substr($detail, 0, 1024);
    die "App Configuration request failed: $detail\n";
}

1;
