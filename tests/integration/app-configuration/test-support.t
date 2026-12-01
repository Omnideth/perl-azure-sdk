use v5.36;

use FindBin qw($Bin);
use lib "$Bin/../../../src/lib", $Bin;
use Test::More;
use Azure::SDK::Core::Error;
use AppConfigurationTestSupport qw(run_app_configuration_test);

my $connection = 'Endpoint=https://perlsdkliveconfig.azconfig.io;Id=private-id;Secret=private-secret';

subtest 'typed errors expose status without credentials' => sub {
    my $error = Azure::SDK::Core::Error->new(
        status => 401,
        message => "Rejected private-id private-secret\n$connection Signature=derived-signature",
    );
    eval { run_app_configuration_test($connection, sub { die $error }) };
    my $detail = $@;
    like($detail, qr/status 401/, 'HTTP status visible');
    unlike($detail, qr/private-id|private-secret|derived-signature|\Q$connection\E/, 'credentials redacted');
    unlike($detail, qr/OBJECT\(0x/, 'no opaque object address');
    is(scalar(() = $detail =~ /\n/g), 1, 'one log line');
};

subtest 'transport errors retain bounded useful details' => sub {
    my $error = Azure::SDK::Core::Error->new(
        status => 599,
        message => 'HTTP 599 error',
        body => "SSL connection failed: certificate verify failed private-secret\n" . ('x' x 2048),
    );
    eval { run_app_configuration_test($connection, sub { die $error }) };
    like($@, qr/certificate verify failed/, 'TLS detail visible');
    unlike($@, qr/private-secret/, 'transport details redacted');
    cmp_ok(length($@), '<', 1100, 'diagnostics bounded');
};

subtest 'other exceptions remain exceptions' => sub {
    my $error = bless {}, 'UnexpectedTestError';
    eval { run_app_configuration_test($connection, sub { die $error }) };
    is($@, $error, 'non-Core exception identity preserved');
};

subtest 'successful and internally caught failures preserve behavior' => sub {
    my $called = 0;
    run_app_configuration_test($connection, sub {
        eval { die Azure::SDK::Core::Error->new(status => 412, message => 'Expected stale ETag') };
        is($@->status, 412, 'expected failure stays programmatically inspectable');
        $called++;
    });
    is($called, 1, 'callback completes');
};

done_testing();
