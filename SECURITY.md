# Security Policy

## Supported Versions

Security fixes target the latest stable CPAN release (`0.002` and newer).
Trial releases (`0.001_*`) are evaluation builds, not a long-term support
branch; upgrade to the latest stable release.

| Version | Security maintenance |
| --- | --- |
| Latest stable CPAN release (`0.002`) | Supported on a best-effort basis |
| Trial releases (`0.001_*`) and older commits | No separate maintenance or backports |
| Current development branch (`main`) | Reports accepted on a best-effort basis |

## Reporting A Vulnerability

Email [omnideth@gmail.com](mailto:omnideth@gmail.com) privately with the subject
`perl-azure-sdk security report`. Do not disclose a suspected vulnerability in
a public issue, pull request, test fixture, or log attachment. GitHub issue
intake is not open; this email route does not depend on GitHub private
vulnerability reporting being enabled.

Include:

- The affected SDK version or commit, client, Perl version, and operating system.
- Expected and observed behavior, security impact, and reproduction steps.
- A minimal proof of concept using synthetic credentials and disposable data.
- Any relevant redacted request, response, or diagnostic output.

Never send account keys, connection strings, SAS URLs, bearer tokens, private
payloads, or PAUSE credentials. If a credential was exposed, revoke or rotate
it through its issuer; deleting a message or commit does not revoke it.

The maintainer reviews reports privately and coordinates a fix and disclosure
with the reporter. Response and remediation are best effort: there is no
guaranteed response deadline, support SLA, or bug bounty. Do not assume a report
has been received until it is acknowledged.

Report vulnerabilities in Azure itself through
[Microsoft's security reporting process](https://www.microsoft.com/msrc).
This community project is not maintained or supported by Microsoft.
