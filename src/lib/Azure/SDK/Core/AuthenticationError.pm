use v5.36;
use feature 'class';
no warnings 'experimental::class';

class Azure::SDK::Core::AuthenticationError {
    use Carp qw(croak);

    field $message :param :reader = undef;
    field $status  :param :reader = undef;
    field $code    :param :reader = undef;

    ADJUST {
        croak 'Azure::SDK::Core::AuthenticationError requires a message'
            unless defined $message && length $message;
    }

    method throw () {
        die $self;
    }

    method to_string () {
        my $detail = _sanitize_for_log($message);
        $detail .= " (status $status)"                   if defined $status;
        $detail .= ' [' . _sanitize_for_log($code) . ']' if defined $code;
        return $detail;
    }

    method as_hashref () {
        return {
            message => $message,
            status  => $status,
            code    => $code,
        };
    }

    method log_safe () {
        return {
            message => _sanitize_for_log($message),
            status  => $status,
            code    => _sanitize_for_log($code),
        };
    }

    sub _sanitize_for_log ($value) {
        return undef unless defined $value;
        $value =~ s/[\x00-\x1f\x7f]+/ /g;
        return $value;
    }
}

1;

__END__

=encoding utf8

=head1 NAME

Azure::SDK::Core::AuthenticationError - base exception for authentication failures

=head1 SYNOPSIS

  Azure::SDK::Core::AuthenticationError->new(
      message => 'Bearer authentication requires HTTPS outside loopback.',
      code    => 'HttpsRequired',
  )->throw;

=head1 DESCRIPTION

C<Azure::SDK::Core::AuthenticationError> is the standalone Core base class for
authentication errors raised by Core bearer policies and C<Azure::SDK::Identity>
providers.

It intentionally does B<not> inherit from L<Azure::SDK::Core::Error> and omits
any raw C<body> field so raw token-endpoint response payloads can never be
stored or leaked through error objects, and so callers catching service REST
errors via C<Azure::SDK::Core::Error> do not accidentally conflate them with
authentication failures. L<Azure::SDK::Core::Policy::Retry> treats
C<Azure::SDK::Core::AuthenticationError> as terminal so service pipelines never
re-retry failed authentication attempts.

=head1 CONSTRUCTOR

=head2 new

Named parameters:

=over 4

=item C<message>

Required. Redacted, human-readable error message.

=item C<status>

Optional HTTP status code.

=item C<code>

Optional machine-readable error code (for example an OAuth 2.0 or AADSTS code).

=back

=head1 METHODS

=head2 message

Returns the error message.

=head2 status

Returns the HTTP status code, or C<undef>.

=head2 code

Returns the error code, or C<undef>.

=head2 throw

Throws the exception via C<die>.

=head2 to_string

Returns a single-line sanitized summary combining C<message>, C<status>, and
C<code>.

=head2 as_hashref

Returns a hashref of C<message>, C<status>, and C<code>.

=head2 log_safe

Returns a hashref with control characters in C<message> and C<code> collapsed to
spaces for safe single-line logging.

=head1 SEE ALSO

L<Azure::SDK::Core::Error>, L<Azure::SDK::Core::Policy::Retry>

=cut
