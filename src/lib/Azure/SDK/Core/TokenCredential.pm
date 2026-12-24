use v5.36;
use feature 'class';
no warnings 'experimental::class';

class Azure::SDK::Core::TokenCredential {
    use Carp qw(croak);

    method get_token ($context) {
        croak ref($self) . ' must implement get_token($context)';
    }
}

1;

__END__

=encoding utf8

=head1 NAME

Azure::SDK::Core::TokenCredential - base contract for OAuth 2.0 token credentials

=head1 DESCRIPTION

Service-neutral Core base class implemented by C<Azure::SDK::Identity::*>
providers. Service clients depend only on this contract (and
L<Azure::SDK::Core::TokenRequestContext> / L<Azure::SDK::Core::AccessToken>).

=head1 METHODS

=head2 get_token

  my $access_token = $credential->get_token($context);

Acquires (or returns from cache) an L<Azure::SDK::Core::AccessToken> for the
supplied L<Azure::SDK::Core::TokenRequestContext>.

=cut
