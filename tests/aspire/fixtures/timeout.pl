use v5.36;

use Test::More;
use Time::HiRes qw(sleep);

diag('timeout fixture started');
sleep 30;
pass('fixture eventually succeeds');

done_testing();