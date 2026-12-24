use v5.36;
use feature 'class';
no warnings 'experimental::class';

class Azure::SDK::Core::TokenRequestContext {
    use Carp qw(croak);

    field $scopes     :param = undef;
    field $claims     :param :reader = undef;
    field $tenant_id  :param :reader = undef;
    field $enable_cae :param :reader = 1;

    ADJUST {
        croak 'Azure::SDK::Core::TokenRequestContext requires a non-empty scopes arrayref'
            unless ref $scopes eq 'ARRAY' && $scopes->@* > 0;

        my @normalized;
        for my $scope ($scopes->@*) {
            croak 'TokenRequestContext scope must be a valid ASCII scope string'
                unless defined $scope && !ref $scope && $scope =~ m{\A[A-Za-z0-9_.:/-]+\z};
            push @normalized, $scope;
        }
        $scopes = \@normalized;

        if (defined $tenant_id) {
            croak 'TokenRequestContext tenant_id must be a valid ASCII tenant identifier'
                unless !ref $tenant_id
                && $tenant_id =~ /\A[A-Za-z0-9.-]+\z/
                && $tenant_id !~ /\.\./;
        }

        if (defined $claims) {
            croak 'TokenRequestContext claims must be a non-empty string'
                unless !ref $claims && length $claims;
        }

        $enable_cae = $enable_cae ? 1 : 0;
    }

    method scopes () {
        return [ $scopes->@* ];
    }

    method cache_key () {
        my %uniq = map { $_ => 1 } $scopes->@*;
        my $scope_key = join(' ', sort keys %uniq);
        return join("\0", ($tenant_id // ''), $scope_key, ($claims // ''));
    }
}

1;

__END__

=encoding utf8

=head1 NAME

Azure::SDK::Core::TokenRequestContext - normalized request parameters for token acquisition

=head1 DESCRIPTION

Carries service-owned OAuth C<scopes>, optional CAE C<claims> JSON, optional
C<tenant_id>, and C<enable_cae> flag passed to
L<Azure::SDK::Core::TokenCredential/get_token>.

=head1 METHODS

=head2 scopes

Returns a shallow copy of the validated scopes arrayref.

=head2 claims

Returns the optional decoded UTF-8 CAE claims JSON string, or C<undef>.

=head2 tenant_id

Returns the optional validated tenant identifier, or C<undef>.

=head2 enable_cae

Returns true when Continuous Access Evaluation capability is enabled (default true).

=head2 cache_key

Returns the deterministic normalized cache key C<(tenant_id, sorted deduplicated scopes, claims)>.

=cut
