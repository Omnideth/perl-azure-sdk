use v5.36;
use feature 'class';
no warnings 'experimental::class';

use Azure::SDK::Core::AuthenticationError;

class Azure::SDK::Identity::CredentialUnavailableError
    :isa(Azure::SDK::Core::AuthenticationError) {
    field $credential_name :param :reader = undef;
}

1;

__END__

=encoding utf8

=head1 NAME

Azure::SDK::Identity::CredentialUnavailableError - non-terminal signal that a credential is absent

=head1 DESCRIPTION

Subclass of L<Azure::SDK::Core::AuthenticationError> raised when a credential
provider is not configured or its host/CLI tool is unavailable.
C<DefaultCredential> catches this error and continues to the next provider in
the chain; L<Azure::SDK::Core::Policy::Retry> treats it as terminal if it
escapes to a service pipeline.

=cut
