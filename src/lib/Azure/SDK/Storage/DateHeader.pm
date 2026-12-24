use v5.36;
use feature 'class';
no warnings 'experimental::class';

use Azure::SDK::Core::Policy;

class Azure::SDK::Storage::DateHeader :isa(Azure::SDK::Core::Policy) {
    use Carp qw(croak);
    use POSIX qw(strftime);

    field $clock :param = undef;

    ADJUST {
        $clock //= sub { time };
        croak 'Azure::SDK::Storage::DateHeader clock must be a coderef'
            unless ref $clock eq 'CODE';
    }

    method send ($context, $request, $next) {
        $request->set_header('x-ms-date', _http_date($clock->()));
        return $next->($context, $request);
    }

    sub _http_date ($epoch) {
        return strftime('%a, %d %b %Y %H:%M:%S GMT', gmtime($epoch));
    }
}

1;

__END__

=encoding utf8

=head1 NAME

Azure::SDK::Storage::DateHeader - per-try Storage UTC date header policy

=head1 DESCRIPTION

Sets a fresh RFC 1123 UTC C<x-ms-date> header on every pipeline attempt so
Azure Storage requests authenticated with SAS or Microsoft Entra Bearer tokens
always carry an up-to-date timestamp across retries.

=head1 CONSTRUCTOR

=head2 new

Optional named parameter:

=over 4

=item C<clock>

Optional coderef returning epoch seconds (defaults to C<sub { time }>).

=back

=head1 METHODS

=head2 send

Sets C<x-ms-date> and delegates to C<$next>.

=cut
