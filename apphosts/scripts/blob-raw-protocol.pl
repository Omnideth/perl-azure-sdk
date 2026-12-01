#!/usr/bin/env perl

# Live protocol verification for the Phase 3 Blob contract.
#
# Aspire owns this test entry point and injects the connection string through
# the Blob AppHost's .WithReference(blobs). Run it as an explicit resource:
#
#   aspire start --apphost apphosts/Storage.Blobs.AppHost/Storage.Blobs.AppHost.csproj
#   aspire resource test-04-blob-raw-protocol start --apphost apphosts/Storage.Blobs.AppHost/Storage.Blobs.AppHost.csproj
#
# The unit fixtures in tests/unit/storage-blobs-protocol.t only prove the
# modules are self-consistent. This script proves they agree with a real
# service, which is a different question: an incorrect shared-key
# canonicalization passes the fixtures and fails here. Use the AppHost live
# runbook to select a real Azure account instead of an emulator.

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

use HTTP::Tiny;
use POSIX qw(strftime);

use Azure::SDK::Storage::Blobs::ConnectionString;
use Azure::SDK::Storage::Blobs::Uri;
use Azure::SDK::Storage::Blobs::BlobItem;
use Azure::SDK::Storage::Blobs::Serializer;

# AZURE_STORAGE_CONNECTION_STRING is the portable name. The other two are what
# the AppHost injects for a referenced resource; prefer the resource-scoped one.
my $connection_string = $ENV{BLOBS_CONNECTIONSTRING}
    // $ENV{ConnectionStrings__blobs}
    // $ENV{AZURE_STORAGE_CONNECTION_STRING};

unless ( defined $connection_string && length $connection_string ) {
    print STDERR
        "No blob connection string in the environment.\n",
        "\n",
        "Run the explicit resource through the Blob AppHost:\n",
        "  aspire start --apphost apphosts/Storage.Blobs.AppHost/Storage.Blobs.AppHost.csproj\n",
        "  aspire resource test-04-blob-raw-protocol start --apphost apphosts/Storage.Blobs.AppHost/Storage.Blobs.AppHost.csproj\n";
    exit 2;
}

my $API_VERSION = $ENV{AZURE_SDK_BLOB_API_VERSION} // '2025-11-05';
my $CONTAINER   = $ENV{AZURE_SDK_BLOB_VERIFY_CONTAINER} // join('-', 'phase3-verify', time, $$);

my $connection = Azure::SDK::Storage::Blobs::ConnectionString->parse($connection_string);
my $uri        = Azure::SDK::Storage::Blobs::Uri->from_connection_string($connection);
my $serializer = Azure::SDK::Storage::Blobs::Serializer->new;
my $credential = $connection->credential;
my $http       = HTTP::Tiny->new( timeout => 30 );

print "Azure::SDK Blob protocol verification\n";
print 'connection=' . $connection->to_string . "\n";
print 'api-version=' . $API_VERSION . "\n";
print 'container=' . $CONTAINER . "\n\n";

# Shared-key canonicalization. This is deliberately duplicated here rather than
# imported: Step 2 introduces Azure::SDK::Storage::Blobs::SharedKey, and this
# script is what proves the canonical form is right before that module exists.
sub string_to_sign ( $method, $target, $headers, $body ) {
    my $content_length = defined $body && length $body ? length $body : '';

    my @canonical_headers;
    for my $name ( sort map { lc } grep { /^x-ms-/i } keys %{$headers} ) {
        my ($original) = grep { lc($_) eq $name } keys %{$headers};
        my $value = $headers->{$original} // '';
        $value =~ s/\r?\n\s*/ /g;
        push @canonical_headers, "$name:$value";
    }

    # "/{account}" + the encoded URI path, then decoded query values.
    my $resource = '/' . $connection->account_name . $target->{canonical_path};
    for my $name ( sort keys %{ $target->{canonical_query} } ) {
        $resource .= "\n$name:" . $target->{canonical_query}{$name};
    }

    return join( "\n",
        uc $method,
        $headers->{'Content-Encoding'}    // '',
        $headers->{'Content-Language'}    // '',
        $content_length,
        $headers->{'Content-MD5'}         // '',
        $headers->{'Content-Type'}        // '',
        '',
        $headers->{'If-Modified-Since'}   // '',
        $headers->{'If-Match'}            // '',
        $headers->{'If-None-Match'}       // '',
        $headers->{'If-Unmodified-Since'} // '',
        $headers->{'Range'}               // '',
    ) . "\n"
        . ( @canonical_headers ? join( "\n", @canonical_headers ) . "\n" : '' )
        . $resource;
}

sub send_request ( $label, $method, $target, %args ) {
    my $headers = $args{headers} // {};
    my $body    = $args{body};

    $headers->{'x-ms-date'}     = strftime( '%a, %d %b %Y %H:%M:%S GMT', gmtime );
    $headers->{'x-ms-version'}  = $API_VERSION;
    $headers->{'Authorization'} =
        $credential->authorization_header( string_to_sign( $method, $target, $headers, $body ) );

    my %options = ( headers => $headers );
    if ( defined $body ) {
        $options{content}                   = $body;
        $options{headers}{'Content-Length'} = length $body;
    }

    my $response = $http->request( $method, $target->{url}, \%options );
    printf "%-24s %-6s %s\n", $label, $method, $response->{status};

    return $response;
}

my $failures = 0;

sub check ( $label, $condition ) {
    say( ( $condition ? '  ok   ' : '  FAIL ' ) . $label );
    $failures++ unless $condition;
    return;
}

my $cleanup_needed = 0;
END {
    if ($cleanup_needed) {
        my $response = send_request(
            'cleanup', 'DELETE', $uri->for_container( $CONTAINER, { restype => 'container' } ) );
        warn "Blob protocol cleanup failed\n" unless $response->{status} == 202;
    }
}

my $created = send_request( 'create-container', 'PUT',
    $uri->for_container( $CONTAINER, { restype => 'container' } ) );
check( 'container created', $created->{status} == 201 );
$cleanup_needed = 1 if $created->{status} == 201;
exit 1 unless $cleanup_needed;

my $conflict = send_request( 'create-container-again', 'PUT',
    $uri->for_container( $CONTAINER, { restype => 'container' } ) );
my $conflict_error = $serializer->parse_error( $conflict->{content} );
check( 'duplicate container rejected with 409', $conflict->{status} == 409 );
check( 'conflict parsed as ContainerAlreadyExists',
    ( $conflict_error->{code} // '' ) eq 'ContainerAlreadyExists' );

my $payload = "Sometimes there's a crack in the blob.\n";

# A name that exercises segment splitting, space escaping, and multi-byte UTF-8.
# This is the case that fails with HTTP 403 if the canonical path is wrong.
my $awkward = "nested/path with space/\x{e5}\x{df}.txt";

for my $name ( 'alpha-blob.txt', $awkward, 'page-1.txt', 'page-2.txt' ) {
    my $uploaded = send_request(
        'put-blob', 'PUT', $uri->for_blob( $CONTAINER, $name ),
        headers => { 'x-ms-blob-type' => 'BlockBlob', 'Content-Type' => 'text/plain' },
        body    => $payload,
    );
    check( "uploaded $name", $uploaded->{status} == 201 );
}

my $listed = send_request( 'list-blobs', 'GET',
    $uri->for_container( $CONTAINER, { restype => 'container', comp => 'list', maxresults => 2 } ) );
check( 'listing succeeded', $listed->{status} == 200 );

my $page = $serializer->parse_blob_list( $listed->{content} );
check( 'listing honored maxresults',  $page->count == 2 );
check( 'listing reports more pages',  $page->has_more );
check( 'listing echoes container name', ( $page->container_name // '' ) eq $CONTAINER );

my $next = send_request(
    'list-blobs-continued', 'GET',
    $uri->for_container(
        $CONTAINER,
        { restype => 'container', comp => 'list', maxresults => 2, marker => $page->next_marker },
    ),
);
check( 'continuation succeeded', $next->{status} == 200 );

my $page_two = $serializer->parse_blob_list( $next->{content} );
check( 'continuation returned different blobs',
    ( $page_two->items->[0]->name // '' ) ne ( $page->items->[0]->name // '' ) );

# The full round trip: a name that needed encoding, read back out of a listing
# and fed straight into a download. This is the watcher's actual access pattern.
my ($round_trip) = grep { $_->name eq $awkward } @{ $page->items }, @{ $page_two->items };
if ($round_trip) {
    my $downloaded = send_request( 'get-blob-encoded-name', 'GET',
        $uri->for_blob( $CONTAINER, $round_trip->name ) );
    check( 'listed name round-trips into a download', $downloaded->{status} == 200 );
    check( 'downloaded bytes match upload', ( $downloaded->{content} // '' ) eq $payload );

    my $normalized =
        Azure::SDK::Storage::Blobs::BlobItem->normalize_etag( $downloaded->{headers}{etag} );
    check( 'header etag normalizes to the listed etag',
        defined $normalized && $normalized eq $round_trip->etag );
}
else {
    check( 'encoded name present in listing', 0 );
}

my $missing = send_request( 'get-missing-blob', 'GET',
    $uri->for_blob( $CONTAINER, 'does-not-exist.txt' ) );
my $missing_error = $serializer->parse_error( $missing->{content} );
check( 'missing blob returns 404', $missing->{status} == 404 );
check( 'error envelope parsed as BlobNotFound',
    ( $missing_error->{code} // '' ) eq 'BlobNotFound' );

# Names the builder used to reject outright. .NET's suite round-trips
# "///blob///client///" against a live container, and its BlobUriBuilder tests
# cover the CJK pair below, so both should be storable and addressable here too.
# Verifying it rather than trusting the other SDK's test suite is the point of
# this script.
for my $edge (
    [ 'leading slash'    => '/leading-slash.txt' ],
    [ 'trailing slash'   => 'trailing-slash/' ],
    [ 'repeated slash'   => 'a//b.txt' ],
    [ 'many slashes'     => '///blob///client///' ],
    [ 'three-byte UTF-8' => "\x{6591}\x{9ede}" ],
    )
{
    my ( $label, $name ) = @{$edge};

    my $put = send_request(
        'put-edge-blob', 'PUT', $uri->for_blob( $CONTAINER, $name ),
        headers => { 'x-ms-blob-type' => 'BlockBlob', 'Content-Type' => 'text/plain' },
        body    => $payload,
    );
    check( "stored a blob named for $label", $put->{status} == 201 );

    my $get = send_request( 'get-edge-blob', 'GET', $uri->for_blob( $CONTAINER, $name ) );
    check( "read back the blob named for $label",
        $get->{status} == 200 && ( $get->{content} // '' ) eq $payload );

    # The URL the service was actually asked for must decompose back into the
    # same name, which is what makes a listed name safe to feed into a download.
    my $parsed = $uri->parse( $uri->for_blob( $CONTAINER, $name )->{url} );
    check( "url round-trips for $label",
        ( $parsed->{container} // '' ) eq $CONTAINER && ( $parsed->{blob} // '' ) eq $name );
}

my $precondition = send_request(
    'get-blob-if-match', 'GET',
    $uri->for_blob( $CONTAINER, 'alpha-blob.txt' ),
    headers => { 'If-Match' => '"0xDEADBEEF"' },
);
my $precondition_error = $serializer->parse_error( $precondition->{content} );
check( 'failed precondition returns 412', $precondition->{status} == 412 );
check( 'precondition parsed as ConditionNotMet',
    ( $precondition_error->{code} // '' ) eq 'ConditionNotMet' );

my $deleted = send_request( 'cleanup', 'DELETE', $uri->for_container( $CONTAINER, { restype => 'container' } ) );
check( 'container deleted', $deleted->{status} == 202 );
$cleanup_needed = 0 if $deleted->{status} == 202;

print "\n";
say $failures ? "FAILED: $failures check(s)" : 'all checks passed';
exit( $failures ? 1 : 0 );
