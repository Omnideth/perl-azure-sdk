use v5.36;

use FindBin qw($Bin);
use lib "$Bin/../../../src/lib";

use Test::More;

use Azure::SDK::Storage::Blobs;

plan skip_all => 'Run as the test-02-blob-crud-and-paging Aspire resource.'
    unless $ENV{ASPIRE_INTEGRATION_TESTS};

my $connection_string = $ENV{BLOBS_CONNECTIONSTRING}
    // $ENV{'ConnectionStrings__blobs'};
die "Aspire did not inject a Blob connection string\n"
    unless defined $connection_string && length $connection_string;

my $container = join '-', 'blob-azurite', time, $$;
my $blob             = 'alpha-blob.txt';
my $conditional_blob = "client/nested name/\x{6591}\x{9ede}.txt";
my $paged_blob       = 'client/page-two.txt';
my $body             = "blob integration content $$\n";
my $client = Azure::SDK::Storage::Blobs->new(
    connection_string => $connection_string,
);
my $cleanup_needed = 0;

END {
    if ($cleanup_needed) {
        my $cleaned = eval { $client->delete_container($container, if_exists => 1); 1 };
        warn "Blob cleanup failed for $container\n" unless $cleaned;
    }
}

my $created = $client->create_container($container);
$cleanup_needed = 1;
ok(
    $created->status == 201 || $created->status == 204,
    'container created through the Blob client',
);

my $already_exists = $client->create_container($container, if_not_exists => 1);
ok(!defined $already_exists, 'conditional create makes an existing container idempotent');

my $uploaded = $client->upload_blob(
    $container,
    $blob,
    $body,
    content_type => 'text/plain',
    overwrite    => 1,
);
is($uploaded->status, 201, 'service accepts a Block Blob upload');
ok(defined $uploaded->header('etag'), 'upload returns an ETag');

my $downloaded = $client->download_blob($container, $blob);
is($downloaded->body, $body, 'download returns the uploaded bytes');
ok(defined $downloaded->header('etag'), 'download returns an ETag');

for my $name ($conditional_blob, $paged_blob) {
    my $response = $client->upload_blob(
        $container,
        $name,
        $body,
        content_type => 'text/plain',
        overwrite    => 1,
    );
    is($response->status, 201, 'service accepts a Blob used by the paging checks');
}

my $items = $client->list_all_blobs(
    $container,
    prefix      => 'client/',
    max_results => 1,
);
is_deeply(
    [ sort map { $_->name } @{$items} ],
    [ sort ($conditional_blob, $paged_blob) ],
    'listing follows a continuation marker containing an encoded name',
);

my ($conditional_item) = grep { $_->name eq $conditional_blob } @{$items};
ok(defined $conditional_item, 'listing decodes the nested UTF-8 Blob name');

SKIP: {
    skip 'conditional Blob was absent from the listing', 4
        unless defined $conditional_item;

    my $properties = $client->get_blob_properties(
        $container,
        $conditional_blob,
        if_match => $conditional_item,
    );
    is($properties->status, 200, 'listed ETag authorizes a properties request');

    my $conditional_download = $client->download_blob(
        $container,
        $conditional_blob,
        if_match => $conditional_item,
    );
    is($conditional_download->status, 200, 'listed ETag authorizes a download');
    is($conditional_download->body, $body, 'conditional download preserves Blob bytes');

    my $conditional_delete = $client->delete_blob(
        $container,
        $conditional_blob,
        if_match => $conditional_item,
    );
    is($conditional_delete->status, 202, 'listed ETag authorizes a delete');
}

my $paged_deleted = $client->delete_blob($container, $paged_blob);
is($paged_deleted->status, 202, 'second paged Blob deleted');

my $missing_blob = $client->delete_blob(
    $container,
    'already-deleted.txt',
    if_exists => 1,
);
ok(!defined $missing_blob, 'conditional delete makes a missing Blob idempotent');

my $deleted = $client->delete_container($container);
is($deleted->status, 202, 'container deleted through the Blob client');
$cleanup_needed = 0;

done_testing();