use v5.36;

use FindBin qw($Bin);
use File::Spec ();
use Test::More;

my $seed_file = File::Spec->rel2abs("$Bin/../../data/seed/blob/alpha-blob.txt");

ok(-f $seed_file, 'alpha blob seed file exists');

open my $fh, '<', $seed_file or die "Unable to read $seed_file: $!";
my $content = do { local $/; <$fh> };
close $fh;

chomp $content;
is(
    $content,
    "Sometimes there's a crack in the blob that I can peer through to read it for what it really is.",
    'alpha blob seed file contains the expected repeatable smoke-test content',
);

done_testing();
