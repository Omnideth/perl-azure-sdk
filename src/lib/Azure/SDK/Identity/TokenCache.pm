use v5.36;
use feature 'class';
no warnings 'experimental::class';

class Azure::SDK::Identity::TokenCache {
    use Carp qw(croak);
    use Scalar::Util qw(blessed);

    field $clock        :param = undef;
    field $pid_provider :param = undef;
    field $refresh_skew :param :reader = 300;
    field $pid          = undef;
    field %entries;

    ADJUST {
        $clock        //= sub { time };
        $pid_provider //= sub { $$ };
        croak 'Azure::SDK::Identity::TokenCache clock must be a coderef'
            unless ref $clock eq 'CODE';
        croak 'Azure::SDK::Identity::TokenCache pid_provider must be a coderef'
            unless ref $pid_provider eq 'CODE';
        croak 'Azure::SDK::Identity::TokenCache refresh_skew must be a non-negative integer'
            unless defined $refresh_skew && $refresh_skew =~ /\A\d+\z/;
        $pid = $pid_provider->();
    }

    method _reset_if_forked () {
        my $current_pid = $pid_provider->();
        if ($current_pid != $pid) {
            %entries = ();
            $pid = $current_pid;
        }
    }

    method get ($context) {
        $self->_reset_if_forked;
        return undef if defined $context->claims;

        my $key = $context->cache_key;
        my $token = $entries{$key};
        return undef unless defined $token;

        my $now = $clock->();
        if ($token->is_stale($now, $refresh_skew)) {
            delete $entries{$key};
            return undef;
        }
        return $token;
    }

    method set ($context, $token) {
        $self->_reset_if_forked;
        return if defined $context->claims;
        croak 'TokenCache requires an Azure::SDK::Core::AccessToken'
            unless blessed($token) && $token->isa('Azure::SDK::Core::AccessToken');
        $entries{ $context->cache_key } = $token;
    }

    method clear () {
        %entries = ();
        $pid = $pid_provider->();
    }

    method size () {
        $self->_reset_if_forked;
        return scalar keys %entries;
    }
}

1;

__END__

=encoding utf8

=head1 NAME

Azure::SDK::Identity::TokenCache - per-credential fork-safe in-memory token cache

=head1 DESCRIPTION

Caches L<Azure::SDK::Core::AccessToken> objects keyed by normalized
C<(tenant_id, sorted deduplicated scopes, claims)>. Honors C<refresh_on> first,
falling back to a 5-minute (300s) skew before C<expires_on`, and never returns
stale tokens. Checks C<$$> on every access to invalidate inherited entries after
C<fork()>. Bypasses cache lookup and storage for CAE claims-bearing contexts so
step-up challenges always fetch a fresh token.

=cut
