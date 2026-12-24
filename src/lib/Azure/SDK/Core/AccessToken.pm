use v5.36;
use feature 'class';
no warnings 'experimental::class';

use Azure::SDK::Core::SecretString;

class Azure::SDK::Core::AccessToken {
    use Carp qw(croak);
    use Scalar::Util qw(blessed);

    field $token      :param :reader = undef;
    field $expires_on :param :reader = undef;
    field $refresh_on :param :reader = undef;
    field $token_type :param :reader = 'Bearer';

    ADJUST {
        if (blessed($token) && $token->isa('Azure::SDK::Core::SecretString')) {
            my $raw = $token->reveal;
            croak 'Azure::SDK::Core::AccessToken requires a non-empty token'
                unless defined $raw && length $raw && $raw !~ /\A\s*\z/;
        }
        elsif (defined $token && !ref $token && length $token && $token !~ /\A\s*\z/) {
            $token = Azure::SDK::Core::SecretString->new(value => $token);
        }
        else {
            croak 'Azure::SDK::Core::AccessToken requires a non-empty token';
        }

        croak 'Azure::SDK::Core::AccessToken requires numeric UTC epoch expires_on'
            unless defined $expires_on && !ref $expires_on && $expires_on =~ /\A\d+(?:\.\d+)?\z/;
        $expires_on += 0;

        if (defined $refresh_on) {
            croak 'Azure::SDK::Core::AccessToken refresh_on must be numeric UTC epoch'
                unless !ref $refresh_on && $refresh_on =~ /\A\d+(?:\.\d+)?\z/;
            $refresh_on += 0;
        }

        croak 'Azure::SDK::Core::AccessToken requires a non-empty token_type'
            unless defined $token_type && !ref $token_type && length $token_type && $token_type !~ /\s/;
    }

    method is_stale ($now = time, $skew = 300) {
        return 1 if defined $refresh_on && $now >= $refresh_on;
        return $now >= ($expires_on - $skew) ? 1 : 0;
    }
}

1;

__END__

=encoding utf8

=head1 NAME

Azure::SDK::Core::AccessToken - protected OAuth 2.0 access token and expiry metadata

=head1 DESCRIPTION

Wraps an opaque OAuth 2.0 access token in L<Azure::SDK::Core::SecretString>
alongside its UTC epoch C<expires_on>, optional proactive C<refresh_on>, and
C<token_type> (default C<Bearer>).

=head1 METHODS

=head2 token

Returns the L<Azure::SDK::Core::SecretString> wrapping the token value.

=head2 expires_on

Returns UTC epoch seconds when the token expires.

=head2 refresh_on

Returns optional UTC epoch seconds when proactive refresh should occur, or
C<undef>.

=head2 token_type

Returns the OAuth token scheme (defaults to C<Bearer>).

=head2 is_stale

  my $stale = $access_token->is_stale($now, $skew);

Honors C<refresh_on> when present, otherwise checks C<$now E<gt>= $expires_on - $skew>
(default skew 300 seconds / 5 minutes).

=cut
