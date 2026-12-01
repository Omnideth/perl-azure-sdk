# Authentication Roadmap

This roadmap should be updated as work is done.

Overall status: 🟡 In progress

This document owns the authentication model for the Perl Azure SDK. It explains
the supported mechanisms, records how the major Azure SDKs expose them, and
turns Shared Key, shared access signature (SAS), and Microsoft Entra OAuth 2.0
support into explicit implementation work.

The top-level schedule remains in
[`perl-azure-sdk-roadmap.md`](perl-azure-sdk-roadmap.md). Deferred feature IDs
and cross-client retrofit state remain in
[`delayed-implementation-features.md`](delayed-implementation-features.md), and
observable compatibility differences remain in
[`interoperability-roadmap.md`](interoperability-roadmap.md).

The initial public release takes one bounded slice from this roadmap: preserve
the existing Storage Shared Key and App Configuration HMAC paths. Step 3 is now
complete: Blob, Queue, and Table can consume independently generated account
and service SAS values. SAS issuance, stored access policy management,
user-delegation SAS, and Entra credentials remain later work.

## Roadmap Overview

| Step # | Name | Blocker | Status |
| --- | --- | --- | --- |
| 1 | [Lock the authentication model](#1-lock-the-authentication-model) | - | ✅ Done |
| 2 | [Preserve and audit Shared Key signing](#2-preserve-and-audit-shared-key-signing) | 1 | 🟡 In progress |
| 3 | [Accept precomputed Storage SAS credentials](#3-accept-precomputed-storage-sas-credentials) | 1 | ✅ Done |
| 4 | [Build Storage SAS issuance](#4-build-storage-sas-issuance) | 3 | ⬜ Planned |
| 5 | [Implement Entra OAuth token credentials](#5-implement-entra-oauth-token-credentials) | 1 | ⬜ Planned |
| 6 | [Build default, hosted, and federated credential flows](#6-build-default-hosted-and-federated-credential-flows) | 5 | ⛔ Blocked |
| 7 | [Integrate the complete auth portfolio](#7-integrate-the-complete-auth-portfolio) | 2, 4, 5; 6 for credential chains | ⛔ Blocked |
| 8 | [Validate every advertised auth mode](#8-validate-every-advertised-auth-mode) | New modes from 4-7, when advertised | 🟡 In progress |

## Goal And Scope

The SDK will offer three practical authentication categories:

1. **Shared Key request signing**, implemented with HMAC-SHA256, for services
   such as Azure Storage and Azure App Configuration that expose account or
   access keys.
2. **SAS delegation**, where a time-bounded signed token grants narrower access
   without giving the caller the signing key.
3. **Microsoft Entra OAuth 2.0 bearer tokens**, acquired through a shared
   `TokenCredential` contract and authorized by each service, commonly through
   Azure RBAC.

These are public authentication offerings, not three unrelated cryptographic
primitives. HMAC is the mechanism under current Shared Key signing and many SAS
token signatures. SAS is a delegation format and workflow. OAuth 2.0 is the
token authorization protocol used with Entra.

For the initial release, "SAS support" means consumption of precomputed
account/service SAS through the public Storage clients. It does not mean that
the Perl SDK can issue SAS values. Azure portal, Azure CLI, PowerShell, a
reference SDK, or a trusted service may issue the token.

Anonymous access is not a fourth production offering. It remains available
only where a service explicitly supports public data or where a loopback
emulator requires it. Future service-specific API keys, resource tokens, or
proof-of-possession schemes must be evaluated when such a client enters scope;
they should not be forced into one of these categories inaccurately.

## Authentication, Authorization, And Delegation

| Concept | Question answered | Examples in this SDK |
| --- | --- | --- |
| Authentication | Who or what is making the request, or what secret does it possess? | Entra principal, Storage account key, App Configuration access key |
| Authorization | What may that caller do to this resource? | Azure RBAC role, Shared Key account authority, SAS permissions |
| Delegation | How can narrower, temporary authority be passed to another caller? | Storage service, account, or user-delegation SAS |

```mermaid
flowchart LR
    key[Long-lived service key]
    request[Canonical HTTP request]
    signed[HMAC-signed request]
    sas[SAS token]
    caller[Delegated caller]
    oidc[External OIDC issuer]
    entra[Microsoft Entra token endpoint]
    bearer[OAuth 2.0 access token]
    service[Azure data-plane service]

    key -->|sign every request| signed
    request --> signed
    signed --> service
    key -->|sign bounded delegation| sas
    sas --> caller
    caller -->|SAS-bearing request| service
    oidc -->|federated assertion| entra
    entra --> bearer
    bearer -->|Authorization: Bearer| service
```

## Shared Key And HMAC

HMAC is a keyed message authentication code. It proves that the sender knew a
shared secret and that the signed representation was not changed. It does not
encrypt the request body or hide headers, so TLS is still required.

For an abstract request:

```text
content_hash = Base64(SHA256(body_bytes))
string_to_sign = canonicalize(method, path, query, headers, content_hash)
signature = Base64(HMAC-SHA256(Base64Decode(secret), string_to_sign))
```

The client sends the signature and a public key identifier, not the secret.
The service finds its copy of the secret, independently canonicalizes and signs
the received request, and accepts it only when the signatures match.

```mermaid
sequenceDiagram
    participant Client
    participant Service

    Client->>Client: Hash exact body bytes
    Client->>Client: Canonicalize method, URI, and signed headers
    Client->>Client: HMAC-SHA256 with shared secret
    Client->>Service: Request + date + key ID + signature
    Service->>Service: Reject stale timestamp or unknown key ID
    Service->>Service: Recompute signature from received request
    alt Signatures match
        Service-->>Client: Authorized response
    else Request changed or secret is wrong
        Service-->>Client: 401 or 403
    end
```

Canonicalization is service-specific. Azure Storage Blob/Queue and Table do not
use identical strings to sign, and App Configuration uses its own
`HMAC-SHA256` header format. The generic Core credential may hold a key and
perform HMAC, but each service policy must own its exact canonicalization.

Current implementations are:

- `Azure::SDK::Core::Credential::SharedKey`, which protects the account key and
  provides HMAC-SHA256 signing.
- Storage-specific policies for Blob, Queue, and Table request
  canonicalization.
- `Azure::SDK::AppConfiguration::Hmac`, which signs the HTTP method, exact
  encoded path and query, timestamp, host, and body hash.
- Per-try placement after Retry, so every retry receives a fresh timestamp and
  signature.

Shared Key is useful for emulator compatibility, bootstrap, and services that
still require local keys. It has a broad blast radius: anyone holding the key
can usually mint signatures until the key is rotated. Production guidance
should prefer Entra managed identity where the service supports it.

## Shared Access Signatures

A SAS is a signed bearer token. The signer chooses a resource scope,
permissions, protocol restrictions, optional IP restrictions, and validity
window, then signs those fields. The recipient gets the token, not the signing
key.

Possession is sufficient to use a SAS. Its signature makes it tamper-evident;
it does not stop a leaked token from being replayed within its validity and
scope. SAS values must therefore be treated like passwords: use TLS, redact URL
queries and headers, keep lifetimes short, grant least privilege, account for
clock skew, and have a revocation plan.

```mermaid
sequenceDiagram
    participant Issuer
    participant Entra as Microsoft Entra ID
    participant Client as Delegated client
    participant Storage as Azure Storage

    opt User-delegation SAS
        Issuer->>Entra: Acquire OAuth access token
        Entra-->>Issuer: Short-lived access token
        Issuer->>Storage: Request user delegation key
        Storage-->>Issuer: User delegation key
    end
    Issuer->>Issuer: Sign resource, permissions, and expiry
    Issuer-->>Client: SAS URI or token
    Client->>Storage: Request with SAS query parameters
    Storage->>Storage: Verify signature, scope, permissions, and time
    Storage-->>Client: Authorized response
```

Azure Storage defines three SAS families:

| SAS type | Signing authority | Intended scope | Stored access policy |
| --- | --- | --- | --- |
| User delegation SAS | User delegation key obtained with Entra credentials | Delegated Storage resource access | No |
| Service SAS | Storage account key | One Storage service and its resources | Optional |
| Account SAS | Storage account key | One or more Storage services, including selected service-level operations | No |

Microsoft recommends user-delegation SAS where supported because the issuer can
obtain the signing material through Entra instead of possessing the account
key. The implementation must verify exact service and REST-version support
before exposing builders for Blob, Queue, or Table; documentation breadth alone
is not an executable compatibility claim.

Storage transmits SAS as URI query parameters. Service Bus and Event Hubs also
call their tokens SAS, but their token shape, resource canonicalization, rights,
renewal behavior, and transport placement are messaging-specific. They require
a separate authorization-header/AMQP policy when those clients enter scope.
`Azure::SDK::Core::Credential::Sas`, which appends a query string, must not be
reused blindly for messaging SAS.

The Core has a bounded, endpoint-bound query credential, and Blob, Queue, and
Table now accept precomputed SAS through three public input forms. Offline
tests cover construction, request shaping, retries, and conflicts. Keyless
children exercise account and service SAS through all three input forms
against Aspire-managed Azurite, including operation coverage and permission
denials without credential disclosure. The maintainer confirmed the
[initial-release live gate](../initial-release-roadmap.md#5-validate-against-live-azure)
complete on 2026-11-06. That confirmation closes the selected precomputed-SAS
slice, not SAS issuance, user delegation, or Entra support.

## Entra, OAuth 2.0, And OIDC

Microsoft Entra ID is the identity provider and authorization authority. Azure
SDK service clients normally use it by acquiring a short-lived OAuth 2.0 access
token for the service audience, then sending:

```http
Authorization: Bearer <access-token>
```

The service validates the token and applies its authorization model, usually
Azure RBAC. App Configuration, for example, distinguishes data-plane roles such
as App Configuration Data Reader and App Configuration Data Owner. Storage has
its own Blob, Queue, and Table data roles.

```mermaid
sequenceDiagram
    participant App
    participant Credential as TokenCredential
    participant Source as Secret, managed identity, CLI, or OIDC assertion
    participant Entra as Microsoft Entra ID
    participant Service as Azure service

    App->>Credential: get_token(service scope)
    Credential->>Source: Resolve application or user identity
    Source-->>Credential: Credential material or federated assertion
    Credential->>Entra: OAuth 2.0 token request
    Entra-->>Credential: Access token + expiry
    Credential-->>App: Cached AccessToken
    App->>Service: Authorization: Bearer access-token
    Service->>Service: Validate audience, issuer, expiry, and RBAC
    Service-->>App: Authorized response
```

OAuth 2.0 and OpenID Connect are related but not interchangeable:

| Protocol or token | Primary purpose | SDK relevance |
| --- | --- | --- |
| OAuth 2.0 | Delegated or application authorization to call an API | Azure service clients send access tokens |
| OpenID Connect | User authentication and sign-in, layered on OAuth 2.0 | Interactive applications can receive ID tokens |
| OIDC federated assertion | Proof issued by an external identity provider | Workload identity exchanges it with Entra for an Azure access token |
| ID token | Claims about an authenticated user and sign-in event | Not sent to Azure data-plane clients as their bearer credential |
| Access token | Authority to call a target resource/audience | Sent to the Azure service |

An AKS workload or GitHub workflow may obtain an OIDC token from its host and
present that token to Entra as a federated client assertion. Entra then issues
the OAuth access token consumed by Azure Storage, App Configuration, or another
service. That makes OIDC part of credential acquisition, not the data-plane
authorization scheme.

The SDK must treat Azure service access tokens as opaque. A token often looks
like a JWT, but client code must not depend on decoding it. The service, not the
SDK client, validates its claims and format.

The target identity package is service-neutral:

- `Azure::Identity::AccessToken` carries protected token text and expiration.
- `Azure::Identity::TokenCredential` acquires a token for caller-supplied
  scopes.
- Environment, client-secret, client-certificate, managed-identity, and
  workload-identity credentials implement that contract.
- `DefaultCredential` tries an explicit, documented chain for hosted and local
  development environments.
- Service clients own audiences and scopes. Examples include
  `https://storage.azure.com/.default` and
  `https://appconfig.azure.com/.default` in public Azure.

## Comparison With Other Azure SDKs

The major Azure App Configuration SDKs expose the same two constructor styles:

| SDK | Access-key path | Entra path |
| --- | --- | --- |
| .NET | `ConfigurationClient(connectionString)` | `ConfigurationClient(endpoint, TokenCredential)` |
| Python | `AzureAppConfigurationClient.from_connection_string(...)` | `AzureAppConfigurationClient(endpoint, credential)` |
| Java | `ConfigurationClientBuilder.connectionString(...)` | `.endpoint(...).credential(TokenCredential)` |
| JavaScript | `new AppConfigurationClient(connectionString)` | `new AppConfigurationClient(endpoint, tokenCredential)` |

The connection-string overload hides HMAC signing. The endpoint-plus-credential
overload delegates token acquisition to the language's Azure Identity package.
The Perl API should follow this separation rather than asking callers to build
authorization headers.

Across service families, the practical matrix is:

| Service family | Shared Key or access key | SAS | Entra OAuth 2.0 | Perl direction |
| --- | --- | --- | --- | --- |
| Blob, Queue, Table Storage | Yes | Yes | Yes | Support all three; prefer Entra, then user-delegation SAS |
| App Configuration | HMAC access key | No Storage-style SAS | Yes | Keep HMAC and add `TokenCredential` |
| Service Bus and Event Hubs | Local shared access policies | Messaging SAS | Yes | Add Entra and messaging-specific SAS with AMQP/HTTP transport |
| Key Vault | No general data-plane shared key | No | Yes | Entra-only client |
| Cosmos DB | Account key/resource-token forms vary by API | Service-specific | Supported for eligible APIs | Decide against the exact NoSQL contract in its service phase |

.NET, Python, Java, and JavaScript Storage SDKs all provide Identity integration,
SAS-bearing client construction, and helpers for generating Storage SAS values.
Their exact builder/type names differ, but the architectural split is stable:
credential acquisition belongs in Core/Identity, while service packages own
canonicalization, scopes, permissions, and SAS resource models.

## Target Public API Shape

The following is directional, not implemented API:

```perl
# Existing connection-string path: Shared Key or service access key.
my $configuration = Azure::SDK::AppConfiguration->new(
    connection_string => $connection_string,
);

# Future Entra path.
my $configuration = Azure::SDK::AppConfiguration->new(
    endpoint   => $endpoint,
    credential => Azure::Identity::DefaultCredential->new,
);

# Initial-release precomputed Storage SAS path.
my $blobs = Azure::SDK::Storage::Blobs->new(
    endpoint   => $endpoint,
    credential => Azure::SDK::Core::Credential::Sas->new(
        token => $sas_token,
    ),
);
```

Service-specific builders should return a protected token or SAS URI and use
typed permissions, resource types, protocol, start, and expiry values. They
must not accept a free-form hash that silently generates a differently scoped
signature after a service version changes.

## Security Baseline

- Require TLS for every non-loopback authenticated endpoint.
- Keep keys, client secrets, access tokens, delegation keys, and SAS values in
  `SecretString` or an equivalent opaque value.
- Never log `Authorization`, SAS query parameters, client assertions, or raw
  token endpoint responses.
- Acquire or sign credentials inside the per-try pipeline boundary so retries
  cannot replay stale dates or expired tokens.
- Cache OAuth access tokens until a documented expiry skew; serialize refresh
  so concurrent callers do not stampede the token endpoint.
- Validate authority hosts, audiences, tenants, endpoints, and redirect URIs;
  support sovereign cloud configuration without accepting arbitrary token
  destinations.
- Give SAS tokens the narrowest resource, permissions, protocol, and lifetime;
  support stored access policies only where the service contract does.
- Keep emulator exceptions explicit and loopback-only. Emulator acceptance
  never proves a production authentication mode.

## Alternatives And Decisions

| Topic | Preferred approach | Alternative | Tradeoff or rejection reason |
| --- | --- | --- | --- |
| Initial-release SAS scope | Consume independently generated account/service SAS | Build SAS issuance and user delegation before release | Consumption supplies a second Storage auth option without coupling release to Entra or new signing APIs |
| Production default | Entra managed/workload identity | Shared Key connection string | Entra offers short-lived tokens, RBAC, and identity-level auditability |
| Delegated Storage access | User-delegation SAS where verified | Account-key service/account SAS | Account-key SAS requires possession of a broader long-lived key |
| Existing key compatibility | Retain service-specific Shared Key/HMAC | Remove local-key auth after Entra lands | Emulators, migration, and supported Azure contracts still require it |
| Identity API | Shared `TokenCredential` and `AccessToken` | Service-specific login methods | One identity implementation avoids divergent caching and refresh rules |
| SAS builders | Typed, service-owned builders | One generic string/hash builder | SAS canonicalization, permissions, and resource fields differ by service |
| Messaging SAS | Dedicated Service Bus/Event Hubs policy | Reuse query-only Core SAS | Messaging uses a different token contract and transport placement |
| OIDC positioning | Credential source for federation and sign-in | Call all Entra auth OIDC | Azure data-plane clients consume OAuth access tokens, not ID tokens |

## 1. Lock The Authentication Model

Outcome: contributors and users share one precise vocabulary and support
matrix before public constructors multiply.

- [x] Define Shared Key signing, SAS delegation, Entra OAuth, and OIDC roles.
- [x] Establish Entra as the preferred production default where supported.
- [x] Keep service-specific signing and scopes outside generic credentials.
- [x] Record current .NET, Python, Java, and JavaScript App Configuration shapes.
- [x] Identify Storage and messaging as distinct SAS families.
- [x] Link the implementation track to Phases 13-15 and the deferred register.

Validation: Markdown links and diagrams render, and the service matrix agrees
with current official Azure authentication documentation.

Gate: every new credential proposal can be classified without treating HMAC,
SAS, OAuth, and OIDC as interchangeable names.

[Back to roadmap overview](#roadmap-overview)

## 2. Preserve And Audit Shared Key Signing

Outcome: existing Storage and App Configuration key paths remain correct while
new credentials are added beside them.

- [x] Protect generic Storage account keys with `SecretString`.
- [x] Keep Blob, Queue, Table, and App Configuration canonicalization in their
  service policies.
- [x] Re-sign every retry after Retry mutates request timing.
- [ ] Reject remote plaintext Shared Key endpoints while retaining support for
  Aspire-managed emulator hostnames; App Configuration HMAC and Storage SAS
  already reject remote HTTP targets. Continue redacting authorization material.
- [x] Add live-Azure Shared Key regression gates for every current client,
  completed through the maintainer-confirmed initial-release live gate.
- [x] Document primary/secondary key rotation without client downtime when
  consumers can be switched and clients recreated before rotating the old key.
- [x] Keep Shared Key Lite outside v1: existing service policies implement
  Shared Key only; add Lite only with separate canonicalization and live tests.

Focused validation: known signature fixtures, retry-time clock changes, encoded
path/query cases, body mutation, wrong-key failures, and live Azure round trips.

Audit finding (reconfirmed 2026-11-06): Storage Shared Key connection-string parsers still
accept explicitly configured remote HTTP endpoints, including a standard
account form with `DefaultEndpointsProtocol=http`. Tests also cover non-loopback
container hostnames used by emulators. A loopback-only restriction would break
those resources. Require an explicit emulator opt-in bound to the intended
endpoint before enforcing HTTPS for Shared Key; until then, never use remote
HTTP for production. Rotation uses Azure Storage's two active keys: switch
all clients and renew affected SAS values before invalidating the old key.

Status: 🟡 In progress. Constructor-only probes still accept remote HTTP for
Blob, Queue, and Table; no Azure requests were made during this audit. Preserve
the explicit emulator-hostname exception design rather than declaring this
hardening task complete from successful HTTPS live tests.

Gate: current clients pass offline canonicalization tests and Phase 14 live
Shared Key tests after all constructor changes.

[Back to roadmap overview](#roadmap-overview)

## 3. Accept Precomputed Storage SAS Credentials

Outcome: Blob, Queue, and Table clients can consume SAS-bearing URLs,
credentials, and supported connection strings without receiving account keys.
This step is required for the initial public release.

- [x] Select precomputed account/service SAS consumption as the
  initial-release scope; defer SAS issuance and user-delegation claims.
- [x] Replace ad hoc SAS query merging with structured `URI` parsing and
  reassembly while preserving encoded service values.
- [x] Reject duplicate, malformed, oversized, fragmented, cross-origin, and
  insecure remote SAS targets.
- [x] Accept `SharedAccessSignature` Storage connection strings where valid.
- [x] Add endpoint-plus-`Credential::Sas` constructors to Blob, Queue, and
  Table without breaking account-key constructors.
- [x] Accept SAS-bearing Blob, Queue, and Table URLs through the same normalized
  internal representation.
- [x] Ensure retries apply a precomputed SAS idempotently.
- [x] Redact every SAS field from diagnostics, exceptions, command output, and
  fixtures.
- [x] Reject expired, tampered, wrong-service, and insufficient-permission
  account SAS against Aspire-managed Azurite in keyless child processes.
- [x] Reject future-start and HTTPS-only account SAS on loopback HTTP against
  Aspire-managed Azurite for Blob, Queue, and Table.
- [x] Validate signed IP restrictions against live Azure; Azurite accepted a
  valid account SAS scoped to the wrong IP. Test clock-skew boundaries and
  service-SAS failures separately.
- [x] Use Aspire-managed Azurite to run each public Storage client with only a
  precomputed SAS; use Shared Key solely in a separate setup/cleanup process.
- [x] Live-test independently generated account and service SAS values for
  Blob, Queue, and Table, including every advertised input form and one
  cross-consumption check with a reference SDK.

Alternative: accepting only complete SAS URLs is smaller, but it prevents a
consistent endpoint-plus-credential API and makes safe endpoint reuse harder.
Support both complete URLs and explicit credentials through one normalized
internal representation.

Historical emulator status (2026-09-25): all three Storage clients accept the three input
forms, and Core retries reapply bound SAS without duplicating query fields.
Aspire-managed Azurite accepts a test-issued read-only account SAS for a Blob
download, Queue peek, and Table entity read in keyless child processes; it
rejects writes in each child. Expired, tampered, and wrong-service tokens are
also rejected by each service. Signed-IP and clock-skew cases, independently
generated service SAS, and the live-Azure matrix remain open before Step 3 can
close. A full-permission account SAS now completes every public Blob, Queue,
and Table operation through all three inputs in keyless children.

Service SAS status (2026-09-25): test-issued container-, queue-, and
table-scoped service SAS values complete Blob upload/download/properties/list/
delete, Queue properties/send/peek/receive/update/delete, and Table
insert/get/replace/merge/query/delete through all three inputs against
Azurite. Read-only writes, wrong-resource, tampered, and expired tokens, plus
container creation, queue listing, and table listing are denied. Azurite
rejects Table transactions under a table service SAS (INT-016); live Azure owns
that claim.
Azurite also rejects SAS values starting in the future and HTTPS-only tokens
sent over HTTP. It did not enforce a signed IP restriction in a focused Table
probe; no Azure IP-enforcement claim follows from emulator behavior.

Disclosure audit (2026-09-25): construction failures for all three services
and input forms omit SAS values, and retried denials keep diagnostics and
`Core::Error` views free of the signature offline. The Azurite children now
capture diagnostics and assert that denied write, expired, tampered,
wrong-service, future-start, and HTTPS-only errors never contain the signature.
The Aspire log sanitizer redacts SAS query fields, and repository fixtures
contain only synthetic signatures. Callers remain responsible for their own
inputs: `Carp::Verbose` backtraces and custom transports can expose constructor
arguments or request URLs. Live Azure error bodies are rechecked in Step 8.

Gate: all three Storage clients complete their existing operations through
endpoint-plus-token, SAS-bearing URL, and `SharedAccessSignature` connection
string inputs against Aspire-managed Azurite; independently generated account
and service SAS values pass the initial-release live-Azure matrix; and expired,
tampered, wrong-service, insufficient-permission, and disclosure tests fail
safely without Shared Key fallback.

Gate status: ✅ Done, from the maintainer's 2026-11-06 confirmation of
[initial-release Step 5](../initial-release-roadmap.md#5-validate-against-live-azure),
including independently generated account/service SAS, all three input forms,
reference-SDK cross-consumption, signed-IP and clock-skew checks, and teardown.
The dated observations above preserve intermediate emulator findings, not
current blockers. This audit adds no Azure run or assertion-count claim.

[Back to roadmap overview](#roadmap-overview)

## 4. Build Storage SAS Issuance

Outcome: callers can create least-privilege Storage delegations without
reimplementing strings to sign.

This step is post-initial-release work. It is not required to consume a SAS
created by Azure portal, Azure CLI, PowerShell, another SDK, or a trusted issuer.

- [ ] Verify exact REST versions and reference-SDK behavior for Blob, Queue,
  and Table before fixing the public model.
- [ ] Add typed service SAS builders with service-specific resource and
  permission types.
- [ ] Add a typed account SAS builder spanning only selected services,
  resource types, permissions, protocols, and times.
- [ ] Add stored access policy CRUD where a service SAS supports it.
- [ ] Bound token and policy sizes and validate times, protocol, IP, identifier,
  and permission ordering before signing.
- [ ] Return protected SAS tokens/URIs whose stringification is redacted.
- [ ] Cross-check deterministic signatures against .NET, Python, Java, or
  JavaScript fixtures for the same inputs.

Alternative: a universal builder would reduce type count but create one broad
bag of fields whose validity changes by service. Prefer small service-owned
builders over a generic cryptographic API.

Gate: service and account SAS values generated by Perl are accepted by Azure,
and equivalent reference-SDK tokens authorize the same Perl client operations.

[Back to roadmap overview](#roadmap-overview)

## 5. Implement Entra OAuth Token Credentials

Outcome: one service-neutral identity layer acquires, protects, caches, and
refreshes Entra access tokens.

- [ ] Implement `Azure::Identity::AccessToken` and `TokenCredential`.
- [ ] Add a Core Bearer policy with scope input, expiry skew, refresh, and
  per-try placement.
- [ ] Implement environment, client-secret, client-certificate,
  managed-identity, and workload-identity credentials accepted for v1.
- [ ] Keep tenant, authority host, cloud, and client configuration independent
  from service endpoint configuration.
- [ ] Normalize transient token endpoint failures separately from unavailable
  credentials and terminal authentication failures.
- [ ] Protect acquired tokens, client secrets, certificate passwords, and
  assertions from logs, dumps, exceptions, and serialization.

Alternative: accepting a static bearer string already works as a low-level Core
primitive, but it cannot refresh or express an Azure Identity contract. Keep it
for tests and externally managed tokens, not as the primary Entra API.

Gate: deterministic tests cover token acquisition, caching, expiry skew,
refresh, authority selection, sovereign clouds, retry ordering, and redaction.

[Back to roadmap overview](#roadmap-overview)

## 6. Build Default, Hosted, And Federated Credential Flows

Outcome: the same service-client code works in local development, Azure hosts,
and federated CI/Kubernetes environments.

Status: ⛔ Blocked on Step 5's token contract and credential implementations.
The technical chain design belongs in [plan 04](04-default-credential-chain.md).

- [ ] Implement `DefaultCredential` with explicit Environment, Workload
  Identity, Managed Identity, Azure CLI, and Azure Developer CLI ordering.
- [ ] Add provider exclusions and deterministic continue-versus-stop rules.
- [ ] Fail fast when a configured hosted credential is broken; continue across
  unavailable developer-tool credentials.
- [ ] Exchange external OIDC assertions through workload identity without
  exposing the assertion or calling it an Azure service access token.
- [ ] Produce one redacted aggregate failure when every provider is unavailable.
- [ ] Keep device-code, authorization-code, on-behalf-of, and browser
  credentials post-v1 unless a delegated-user scenario makes one necessary.

Alternative: copying every .NET/Python IDE provider would maximize method-count
parity but add platform coupling before a Perl consumer needs it. Start with
portable hosted, environment, and CLI providers.

Gate: tests prove chain ordering and failure behavior, then one workload
identity or managed identity flow obtains a live token without a stored client
secret.

[Back to roadmap overview](#roadmap-overview)

## 7. Integrate The Complete Auth Portfolio

Outcome: every eligible service exposes consistent constructor choices while
retaining service-specific authorization rules.

Status: ⛔ Blocked for the complete portfolio on Shared Key hardening, SAS
issuance, and Entra foundations in Steps 2, 4, and 5; chain support also needs
Step 6. Existing Shared Key/precomputed-SAS constructors are already implemented.

- [ ] Retrofit Blob, Queue, and Table with Shared Key, precomputed SAS, and
  Entra constructors.
- [ ] Retrofit App Configuration with endpoint-plus-`TokenCredential` while
  retaining its HMAC connection-string path; do not advertise Storage SAS.
- [ ] Implement user-delegation SAS after both Entra and Storage SAS builders
  exist, for each service whose verified contract supports it.
- [ ] Add App Configuration and Storage audiences/scopes as service options,
  including sovereign cloud values.
- [ ] When Service Bus and Event Hubs enter scope, implement their renewable
  authorization-header/AMQP SAS policy separately from Storage query SAS.
- [ ] Register Cosmos DB and every later service with an explicit supported,
  unsupported, or deferred result for all three offerings.
- [ ] Update examples and POD to prefer managed/workload identity in
  production and use keys only for explicit compatibility scenarios.

Public constructors must reject ambiguous combinations such as connection
string plus endpoint, Shared Key plus SAS, or a token credential without a
service endpoint.

Gate: the back-application matrix, constructor tests, examples, POD, and service
policies agree for every implemented client.

[Back to roadmap overview](#roadmap-overview)

## 8. Validate Every Advertised Auth Mode

Outcome: authentication claims are based on executable Azure evidence rather
than local cryptographic self-consistency.

- [x] Run Shared Key regression tests for Storage and App Configuration in
  the confirmed initial-release campaign.
- [x] Run precomputed SAS tests for Blob, Queue, and Table in that campaign.
- [ ] Generate and consume service, account, and user-delegation SAS values for
  every supported service/resource combination selected for v1.
- [ ] Run an accepted Entra credential flow against every eligible client.
- [x] Cross-consume precomputed SAS values with at least one reference SDK per Storage
  service.
- [x] Prove precomputed-SAS expiry, tampering, wrong-service, permission,
  signed-IP, clock-skew, and disclosure behavior for the selected release scope.
- [ ] Prove wrong audience, expired Entra token, insufficient RBAC, and
  rotated-key failures when those regression scenarios enter scope.
- [x] Delete disposable resources and remove local credentials for the
  confirmed initial-release campaign.

Status: 🟡 In progress. Current release-mode evidence is complete by maintainer
confirmation; future issuance, Entra, and retrofit validation remains open.
Every later campaign must repeat disposal and credential removal.

Local emulators may test parsing, ordering, and supported auth behavior, but
Phase 14 live-Azure gates own production proof. Phase 15 publication remains
blocked until every advertised mode has evidence or an explicit deferral.

Gate: each service/auth pair has a passing live test, a documented unsupported
reason, or a named post-v1 disposition.

[Back to roadmap overview](#roadmap-overview)

## References

- [Azure App Configuration HMAC authentication](https://learn.microsoft.com/azure/azure-app-configuration/rest-api-authentication-hmac)
- [Azure App Configuration with Microsoft Entra ID and RBAC](https://learn.microsoft.com/azure/azure-app-configuration/concept-enable-rbac)
- [Azure Storage Shared Key authorization](https://learn.microsoft.com/rest/api/storageservices/authorize-with-shared-key)
- [Azure Storage SAS overview](https://learn.microsoft.com/azure/storage/common/storage-sas-overview)
- [Azure Blob authorization with Microsoft Entra ID](https://learn.microsoft.com/azure/storage/blobs/authorize-access-azure-active-directory)
- [Microsoft identity platform OAuth 2.0 client credentials flow](https://learn.microsoft.com/entra/identity-platform/v2-oauth2-client-creds-grant-flow)
- [Microsoft identity platform OpenID Connect](https://learn.microsoft.com/entra/identity-platform/v2-protocols-oidc)
- [Azure Service Bus authentication and authorization](https://learn.microsoft.com/azure/service-bus-messaging/service-bus-authentication-and-authorization)
- [Azure Event Hubs SAS authorization](https://learn.microsoft.com/azure/event-hubs/authorize-access-shared-access-signature)

## Changelog

| Timestamp | Summary |
| --- | --- |
