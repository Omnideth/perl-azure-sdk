#!/usr/bin/env perl

use v5.36;

use FindBin qw($Bin);
use File::Spec ();
use Getopt::Long qw(GetOptionsFromArray);
use Scalar::Util qw(blessed);

our $ConfiguredSdkPath;
our $ResolvedSdkPath;

BEGIN {
    $ConfiguredSdkPath = $ENV{AZURE_SDK_MODULE_PATH} // '../../src/lib';
    $ResolvedSdkPath = File::Spec->file_name_is_absolute($ConfiguredSdkPath)
        ? $ConfiguredSdkPath
        : File::Spec->rel2abs($ConfiguredSdkPath, $Bin);

    require lib;
    lib->import($ResolvedSdkPath);
}

use Azure::SDK::Storage::Blobs;

use constant DEFAULT_CONTAINER => 'manual-validation';
use constant DEFAULT_BLOB      => 'alpha-blob.txt';
use constant DEFAULT_MAX_BYTES => 1024 * 1024;

sub usage () {
    return <<'USAGE';
Usage:
  perl tests/manual/blob-test.pl [--container NAME] [--blob NAME]

Purpose:
  Download and print one Blob through the Perl Azure SDK.

Environment:
  BLOBS_CONNECTIONSTRING             Preferred Blob connection string
  ConnectionStrings__blobs           Fallback Blob connection string
  AZURE_SDK_BLOB_MAX_PRINT_BYTES     Maximum printed body (default: 1 MiB)
USAGE
}

sub safe_field ($value) {
  $value //= '<none>';
  $value =~ s/[\x00-\x1f\x7f]/?/g;
  return $value;
}

sub run (%options) {
  my $args = $options{args} // \@ARGV;
  my $env  = $options{env} // \%ENV;
  my $out  = $options{stdout} // *STDOUT;
  my $err  = $options{stderr} // *STDERR;

  my $container = DEFAULT_CONTAINER;
  my $blob      = DEFAULT_BLOB;
  my $help      = 0;
  my $parsed;
  {
    local $SIG{__WARN__} = sub { print {$err} @_ };
    $parsed = GetOptionsFromArray(
      $args,
      'container=s' => \$container,
      'blob=s'      => \$blob,
      'help'        => \$help,
    );
  }

  unless ($parsed && !@{$args}) {
    print {$err} usage();
    return 2;
  }
  if ($help) {
    print {$out} usage();
    return 0;
  }
  unless ( length $container && length $blob ) {
    print {$err} "Container and Blob names must not be empty.\n";
    return 2;
  }

  my $connection_string = $env->{BLOBS_CONNECTIONSTRING}
    // $env->{'ConnectionStrings__blobs'};
  unless ( defined $connection_string && length $connection_string ) {
    print {$err} "No Blob connection string in the environment.\n";
    return 2;
  }

  my $max_bytes = $env->{AZURE_SDK_BLOB_MAX_PRINT_BYTES} // DEFAULT_MAX_BYTES;
  unless ( defined $max_bytes && $max_bytes =~ /\A[0-9]+\z/ && $max_bytes > 0 ) {
    print {$err} "AZURE_SDK_BLOB_MAX_PRINT_BYTES must be a positive integer.\n";
    return 2;
  }

  my $factory = $options{client_factory}
    // sub ($value) {
      return Azure::SDK::Storage::Blobs->new(connection_string => $value);
    };
  my $response = eval {
    my $client = $factory->($connection_string);
    $client->download_blob($container, $blob);
  };
  if ( my $error = $@ ) {
    my $message = blessed($error) && $error->can('to_string')
      ? $error->to_string
      : 'Blob download failed';
    print {$err} "$message\n";
    return 1;
  }

  unless ( defined $response && $response->status == 200 ) {
    print {$err} "Blob download was not confirmed by the service.\n";
    return 1;
  }

  my $body = $response->body // '';
  if ( length($body) > $max_bytes ) {
    print {$err} "Blob body exceeds the configured print limit.\n";
    return 1;
  }

  binmode $out, ':raw';
  my $safe_container = safe_field($container);
  my $safe_blob = safe_field($blob);
  print {$out} "blob-content-begin container=$safe_container name=$safe_blob\n";
  print {$out} $body or do {
    print {$err} "Unable to write Blob body.\n";
    return 1;
  };
  print {$out} "\n" unless $body =~ /\n\z/;
  print {$out} "blob-content-end container=$safe_container name=$safe_blob\n";
  return 0;
}

exit run() unless caller;

1;

