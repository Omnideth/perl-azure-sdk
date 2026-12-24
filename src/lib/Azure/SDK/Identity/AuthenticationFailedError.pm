use v5.36;
use feature 'class';
no warnings 'experimental::class';

use Azure::SDK::Core::AuthenticationError;

class Azure::SDK::Identity::AuthenticationFailedError
    :isa(Azure::SDK::Core::AuthenticationError) {
    field $credential_name :param :reader = undef;
    field $correlation_id  :param :reader = undef;
    field $error_codes     :param = [];
    field $errors          :param = [];

    ADJUST {
        $error_codes = ref $error_codes eq 'ARRAY' ? [ $error_codes->@* ] : [];
        $errors      = ref $errors      eq 'ARRAY' ? [ $errors->@* ]      : [];
    }

    method error_codes () {
        return [ $error_codes->@* ];
    }

    method errors () {
        return [ $errors->@* ];
    }
}

1;

__END__

=encoding utf8

=head1 NAME

Azure::SDK::Identity::AuthenticationFailedError - terminal identity authentication failure

=head1 DESCRIPTION

Subclass of L<Azure::SDK::Core::AuthenticationError> raised for terminal
authentication failures (invalid credentials, rejected tenant/scope, unsupported
v1 certificate configuration, exhausted transient retries, or aggregate
C<DefaultCredential> exhaustion). Causes C<DefaultCredential> to fail fast and
is treated as terminal by L<Azure::SDK::Core::Policy::Retry>. Inherits no raw
C<body> field.

=cut
