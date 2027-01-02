use v5.36;

use FindBin qw($Bin);
use lib "$Bin/..", "$Bin/../../../../../src/lib";

use Azure::SDK::Storage::Tables;
use HttpOptInTestSupport qw(load_http_opt_in_env);

my ($reason) = @ARGV;
die "Missing unexpected-success reason argument\n"
    unless defined $reason && length $reason;

my $ctx = load_http_opt_in_env(require_allow_http_endpoint => 0);
my %args = (connection_string => $ctx->{connection_string});
$args{allow_http_endpoint} = $ctx->{allow_http_endpoint}
    if defined $ctx->{allow_http_endpoint};

Azure::SDK::Storage::Tables->new(%args);
print "UNEXPECTED_SUCCESS: $reason\n";
