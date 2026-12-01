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

use File::Path qw(make_path);
use File::Temp qw(tempfile);
use Getopt::Long qw(GetOptionsFromArray);
use IO::Handle ();
use JSON::PP ();
use POSIX qw(strftime);
use Scalar::Util qw(blessed);
use Time::HiRes ();
use Time::Local qw(timegm);

use Azure::SDK::Storage::Blobs;

use constant CHECKPOINT_VERSION    => 1;
use constant DEFAULT_CONTAINER     => 'phase3-files';
use constant DEFAULT_INTERVAL      => 2;
use constant DEFAULT_MAX_BYTES     => 1024 * 1024;
use constant MAX_CHECKPOINT_BYTES  => 8 * 1024 * 1024;

sub usage () {
    return <<'USAGE';
Usage: blob-watcher.pl [--once]
Environment:
  AZURE_SDK_BLOB_CONTAINER              Blob container (default: phase3-files)
  AZURE_SDK_BLOB_POLL_INTERVAL_SECONDS  Poll interval (default: 2)
  AZURE_SDK_BLOB_CHECKPOINT_FILE         Checkpoint path
  AZURE_SDK_BLOB_MAX_PRINT_BYTES         Maximum printed body (default: 1 MiB)
  BLOBS_CONNECTIONSTRING                 Preferred Blob connection string
  ConnectionStrings__blobs               Fallback Blob connection string
USAGE
}

sub safe_field ($value) {
    $value //= '<none>';
    $value =~ s/[\x00-\x1f\x7f]/?/g;
    return $value;
}

sub write_line ( $handle, $line ) {
    my $bytes = $line;
    utf8::encode($bytes);
    print {$handle} $bytes, "\n" or die "Unable to write watcher output\n";
    return;
}

sub timestamp ($epoch) {
    return strftime( '%Y-%m-%dT%H:%M:%SZ', gmtime($epoch) );
}

sub last_modified_epoch ($value) {
    return 0 unless defined $value;

    my %month = (
        Jan => 0, Feb => 1, Mar => 2, Apr => 3, May => 4, Jun => 5,
        Jul => 6, Aug => 7, Sep => 8, Oct => 9, Nov => 10, Dec => 11,
    );
    my ( $day, $month, $year, $hour, $minute, $second ) = $value =~
        /\A[A-Za-z]{3}, ([0-9]{2}) ([A-Za-z]{3}) ([0-9]{4}) ([0-9]{2}):([0-9]{2}):([0-9]{2}) GMT\z/;
    return 0 unless defined $second && exists $month{$month};

    return eval { timegm( $second, $minute, $hour, $day, $month{$month}, $year ) } // 0;
}

sub new_checkpoint ( $endpoint, $container ) {
    return {
        version   => CHECKPOINT_VERSION,
        endpoint  => $endpoint,
        container => $container,
        blobs     => {},
    };
}

sub load_checkpoint ( $path, $endpoint, $container ) {
    die "Checkpoint path must not be a symbolic link\n" if -l $path;
    return new_checkpoint( $endpoint, $container ) unless -e $path;
    die "Checkpoint path must name a regular file\n" unless -f $path;

    my $size = -s $path;
    die "Checkpoint exceeds the maximum supported size\n"
        if !defined $size || $size > MAX_CHECKPOINT_BYTES;

    open my $handle, '<:raw', $path or die "Unable to read checkpoint\n";
    local $/;
    my $encoded = <$handle>;
    close $handle or die "Unable to finish reading checkpoint\n";

    my $checkpoint = eval { JSON::PP->new->utf8->decode( $encoded // '' ) };
    die "Checkpoint is not valid JSON\n" if $@;
    die "Checkpoint root must be an object\n" unless ref $checkpoint eq 'HASH';
    die "Unsupported checkpoint version\n"
        unless defined $checkpoint->{version}
        && !ref $checkpoint->{version}
        && $checkpoint->{version} =~ /\A[0-9]+\z/
        && $checkpoint->{version} == CHECKPOINT_VERSION;
    die "Checkpoint endpoint does not match this Blob resource\n"
        unless defined $checkpoint->{endpoint} && $checkpoint->{endpoint} eq $endpoint;
    die "Checkpoint container does not match this watcher\n"
        unless defined $checkpoint->{container} && $checkpoint->{container} eq $container;
    die "Checkpoint blobs field must be an object\n"
        unless ref $checkpoint->{blobs} eq 'HASH';

    for my $name ( keys $checkpoint->{blobs}->%* ) {
        my $entry = $checkpoint->{blobs}{$name};
        die "Checkpoint Blob entry is invalid\n"
            unless ref $entry eq 'HASH'
            && defined $entry->{etag}
            && !ref $entry->{etag}
            && length $entry->{etag}
            && JSON::PP::is_bool( $entry->{etag_is_weak} )
            && defined $entry->{processed_at}
            && !ref $entry->{processed_at}
            && $entry->{processed_at} =~
                /\A[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z\z/;
    }

    return $checkpoint;
}

sub save_checkpoint ( $path, $checkpoint ) {
    my $absolute = File::Spec->rel2abs($path);
    die "Checkpoint path must not be a symbolic link\n" if -l $absolute;
    my ( $volume, $directory, $name ) = File::Spec->splitpath($absolute);
    my $parent = File::Spec->catpath( $volume, $directory, '' );
    make_path($parent) unless -d $parent;

    my $encoded = JSON::PP->new->canonical->pretty->utf8->encode($checkpoint);
    my ( $handle, $temporary ) = tempfile( "$name.XXXXXX", DIR => $parent, UNLINK => 0 );
    binmode $handle, ':raw';

    my $error;
    eval {
        print {$handle} $encoded or die "Unable to write checkpoint\n";
        close $handle or die "Unable to close checkpoint\n";
        rename $temporary, $absolute or die "Unable to replace checkpoint\n";
        1;
    } or $error = $@ || "Unable to save checkpoint\n";

    if ($error) {
        close $handle;
        unlink $temporary if -e $temporary;
        die $error;
    }

    return;
}

sub checkpoint_matches ( $checkpoint, $item ) {
    my $entry = $checkpoint->{blobs}{ $item->name };
    return 0 unless defined $entry;
    return 0 unless $entry->{etag} eq ( $item->etag // '' );
    return !!$entry->{etag_is_weak} == !!$item->etag_is_weak;
}

sub record_checkpoint ( $checkpoint, $item, $epoch, $rejected_reason = undef ) {
    my $entry = {
        etag         => $item->etag,
        etag_is_weak => $item->etag_is_weak ? JSON::PP::true : JSON::PP::false,
        processed_at => timestamp($epoch),
    };
    $entry->{rejected_reason} = $rejected_reason if defined $rejected_reason;
    $checkpoint->{blobs}{ $item->name } = $entry;
    return;
}

sub persist_checkpoint ( $path, $checkpoint, $item, $epoch, $save, $rejected_reason = undef ) {
    my $name = $item->name;
    my $existed = exists $checkpoint->{blobs}{$name};
    my $previous = $checkpoint->{blobs}{$name};

    record_checkpoint( $checkpoint, $item, $epoch, $rejected_reason );
    my $saved = eval { $save->( $path, $checkpoint ); 1 };
    unless ($saved) {
        $existed
            ? $checkpoint->{blobs}{$name} = $previous
            : delete $checkpoint->{blobs}{$name};
        die $@ || "Unable to save checkpoint\n";
    }

    return;
}

sub poll_once (%options) {
    my $client     = $options{client};
    my $container  = $options{container};
    my $checkpoint = $options{checkpoint};
    my $path       = $options{checkpoint_path};
    my $max_bytes  = $options{max_bytes};
    my $out        = $options{stdout};
    my $clock      = $options{clock};
    my $save       = $options{checkpoint_writer};
    my $flush      = $options{flusher};

    my $items = $client->list_all_blobs($container);
    my @ordered = sort {
        last_modified_epoch( $a->last_modified ) <=> last_modified_epoch( $b->last_modified )
            || $a->name cmp $b->name
    } @{$items};

    my $failed = 0;
    for my $item (@ordered) {
        last if $options{should_stop}->();
        next if checkpoint_matches( $checkpoint, $item );

        my $name = safe_field( $item->name );
        my $etag = safe_field( $item->etag );
        write_line( $out, "blob-detected container=" . safe_field($container)
                . " name=$name etag=$etag" );

        unless ( defined $item->etag && length $item->etag && !$item->etag_is_weak ) {
            write_line( $out, "blob-error container=" . safe_field($container)
                    . " name=$name reason=missing-or-weak-etag" );
            $failed = 1;
            next;
        }

        if ( defined $item->content_length && $item->content_length > $max_bytes ) {
            write_line( $out, "blob-rejected container=" . safe_field($container)
                    . " name=$name etag=$etag reason=content-length-exceeds-limit" );
            $flush->($out);
            persist_checkpoint(
                $path, $checkpoint, $item, $clock->(), $save,
                'content-length-exceeds-limit',
            );
            next;
        }

        my $response = eval {
            $client->download_blob( $container, $item->name, if_match => $item );
        };
        if ( my $error = $@ ) {
            my $status = blessed($error) && $error->can('status')
                ? $error->status
                : undef;
            my $reason = defined $status && $status == 412
                ? 'etag-changed'
                : 'download-failed';
            write_line( $out, "blob-error container=" . safe_field($container)
                    . " name=$name reason=$reason" );
            $failed = 1;
            next;
        }

        my $body = $response->body // '';
        if ( length($body) > $max_bytes ) {
            write_line( $out, "blob-rejected container=" . safe_field($container)
                    . " name=$name etag=$etag reason=download-exceeds-limit" );
            $flush->($out);
            persist_checkpoint(
                $path, $checkpoint, $item, $clock->(), $save,
                'download-exceeds-limit',
            );
            next;
        }

        write_line( $out, "blob-content-begin name=$name" );
        print {$out} $body or die "Unable to write Blob body\n";
        print {$out} "\n" unless $body =~ /\n\z/;
        write_line( $out, "blob-content-end name=$name" );

        # Output and checkpoint replacement cannot be one transaction. Flush
        # first so a crash can repeat visible output, but never suppress it.
        $flush->($out);

        persist_checkpoint( $path, $checkpoint, $item, $clock->(), $save );
        write_line( $out, "blob-processed container=" . safe_field($container)
                . " name=$name etag=$etag" );
        $flush->($out);
    }

    return $failed ? 0 : 1;
}

sub run (%options) {
    my $args = $options{args} // \@ARGV;
    my $env  = $options{env}  // \%ENV;
    my $out  = $options{stdout} // *STDOUT;
    my $err  = $options{stderr} // *STDERR;
    my $once = 0;

    my $parsed = GetOptionsFromArray( $args, 'once' => \$once );
    unless ( $parsed && !@{$args} ) {
        print {$err} usage();
        return 2;
    }

    my $connection_string = $env->{BLOBS_CONNECTIONSTRING}
        // $env->{'ConnectionStrings__blobs'};
    unless ( defined $connection_string && length $connection_string ) {
        print {$err} "No Blob connection string in the environment.\n";
        return 2;
    }

    my $container = $env->{AZURE_SDK_BLOB_CONTAINER} // DEFAULT_CONTAINER;
    my $interval  = $env->{AZURE_SDK_BLOB_POLL_INTERVAL_SECONDS} // DEFAULT_INTERVAL;
    my $checkpoint_path = $env->{AZURE_SDK_BLOB_CHECKPOINT_FILE}
        // File::Spec->rel2abs( '../../local/blob-watcher/processed.json', $Bin );
    my $max_bytes = $env->{AZURE_SDK_BLOB_MAX_PRINT_BYTES} // DEFAULT_MAX_BYTES;

    unless ( defined $container && length $container ) {
        print {$err} "AZURE_SDK_BLOB_CONTAINER must not be empty.\n";
        return 2;
    }
    unless ( defined $interval && $interval =~ /\A(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)\z/
        && $interval > 0 ) {
        print {$err} "AZURE_SDK_BLOB_POLL_INTERVAL_SECONDS must be positive.\n";
        return 2;
    }
    unless ( defined $max_bytes && $max_bytes =~ /\A[0-9]+\z/ && $max_bytes > 0 ) {
        print {$err} "AZURE_SDK_BLOB_MAX_PRINT_BYTES must be a positive integer.\n";
        return 2;
    }

    binmode $out, ':raw';

    my $factory = $options{client_factory}
        // sub ($value) {
            return Azure::SDK::Storage::Blobs->new(connection_string => $value);
        };
    my $client = eval { $factory->($connection_string) };
    if ($@) {
        print {$err} "Unable to initialize Blob client.\n";
        return 1;
    }

    my $endpoint = $env->{AZURE_SDK_BLOB_ENDPOINT_IDENTITY} // $options{endpoint};
    $endpoint //= eval { $client->uri->endpoint };
    unless ( defined $endpoint && length $endpoint ) {
        print {$err} "Unable to identify Blob endpoint.\n";
        return 1;
    }

    my $checkpoint = eval {
        ($options{checkpoint_loader} // \&load_checkpoint)->(
            $checkpoint_path,
            $endpoint,
            $container,
        );
    };
    if ( my $error = $@ ) {
        $error = safe_field($error);
        print {$err} "Unable to load checkpoint: $error\n";
        return 1;
    }

    eval { $client->create_container($container, if_not_exists => 1); 1 } or do {
        print {$err} "Unable to create Blob container.\n";
        return 1;
    };

    my $stop = 0;
    local $SIG{INT}  = sub { $stop = 1 };
    local $SIG{TERM} = sub { $stop = 1 };

    my $clock = $options{clock} // sub { time };
    my $sleep = $options{sleeper} // sub ($seconds) { Time::HiRes::sleep($seconds) };
    my $save  = $options{checkpoint_writer} // \&save_checkpoint;
    my $flush = $options{flusher} // sub ($handle) {
        $handle->flush or die "Unable to flush watcher output\n";
    };

    while (!$stop) {
        my $succeeded = eval {
            poll_once(
                client            => $client,
                container         => $container,
                checkpoint        => $checkpoint,
                checkpoint_path   => $checkpoint_path,
                max_bytes         => $max_bytes,
                stdout            => $out,
                clock             => $clock,
                checkpoint_writer => $save,
                flusher           => $flush,
                should_stop       => sub { $stop },
            );
        };
        if ($@) {
            write_line( $err, 'Blob watcher poll failed.' );
            return 1 if $once;
        }
        elsif (!$succeeded && $once) {
            return 1;
        }

        last if $once || $stop;
        $sleep->($interval);
    }

    return 0;
}

exit run() unless caller;

1;