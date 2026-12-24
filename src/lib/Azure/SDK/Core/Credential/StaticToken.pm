use v5.36;
use feature 'class';
no warnings 'experimental::class';

use Azure::SDK::Core::Credential;

class Azure::SDK::Core::Credential::StaticToken
    :isa(Azure::SDK::Core::Credential) {
    use Carp qw(croak);
    use URI ();
    use Azure::SDK::Core::SecretString;

    field $token :param = undef;

    ADJUST {
        croak 'Azure::SDK::Core::Credential::StaticToken requires a token'
            unless defined $token && length $token;

        $token = Azure::SDK::Core::SecretString->new(value => $token);
    }

    method applies_to_request () {
        return 1;
    }

    method apply ($request) {
        my $uri = URI->new($request->url);
        croak 'StaticToken target must be an absolute http or https URL with a host'
            unless defined $uri->scheme && $uri->scheme =~ /\Ahttps?\z/
                && defined $uri->host && length $uri->host;
        croak 'StaticToken target must not include userinfo or a fragment'
            if defined $uri->userinfo || defined $uri->fragment;
        croak 'StaticToken target must use HTTPS outside loopback'
            if $uri->scheme eq 'http'
                && $uri->host !~ /\A(?:localhost|127\.0\.0\.1|\[?::1\]?)\z/i;

        $request->set_header('Authorization', 'Bearer ' . $token->reveal);
        return $request;
    }
}

1;

__END__

=encoding utf8

=head1 NAME

Azure::SDK::Core::Credential::StaticToken - static bearer token credential

=head1 SYNOPSIS

  my $credential = Azure::SDK::Core::Credential::StaticToken->new(
      token => $access_token,
  );

=head1 DESCRIPTION

C<Azure::SDK::Core::Credential::StaticToken> authenticates a request with a
fixed bearer token by setting the C<Authorization> header. It is the simplest
credential and a useful building block for tests and for callers that already
hold an access token. Token acquisition and refresh are the concern of the
identity phases.

Only HTTPS targets and loopback HTTP targets (C<localhost>, C<127.0.0.1>, and
C<::1>) are accepted; remote plaintext HTTP URLs, non-HTTP schemes, userinfo,
and fragments are rejected before the C<Authorization> header is added.

=head1 CONSTRUCTOR

=head2 new

Named parameters:

=over 4

=item C<token>

Required. The bearer token value.

=back

=head1 METHODS

=head2 apply

Sets C<Authorization: Bearer E<lt>tokenE<gt>> on the request.

=head1 SEE ALSO

L<Azure::SDK::Core::Credential>

=cut
