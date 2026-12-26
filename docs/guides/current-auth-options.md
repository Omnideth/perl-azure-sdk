# Current Authentication Options

This guide describes the authentication paths exposed by the current public
service clients. It distinguishes implemented client behavior from future
authentication work and from network controls such as private endpoints.

In this guide, an authentication option is **available through a public client**
only when a caller can construct a Blob, Queue, Table, or App Configuration
client with that credential and complete service operations. A credential class
existing in Core does not by itself make that option available through a
service client.

## Current Support At A Glance

| Client | Available authentication | Configuration | Validation evidence |
| --- | --- | --- | --- |
| Blob Storage | Storage Shared Key; precomputed SAS | Account-key connection string; endpoint plus SAS credential, SAS-bearing service endpoint, or SAS connection string | Shared Key Azurite integration; every public operation through all three SAS inputs with an account SAS against Azurite |
| Queue Storage | Storage Shared Key; precomputed SAS | Same three SAS forms and account-key connection string | Shared Key Azurite integration; every public operation through all three SAS inputs with an account SAS against Azurite |
| Table Storage | Storage Shared Key; precomputed SAS | Same three SAS forms and account-key connection string | Shared Key Azurite integration; every public operation, including transactions, through all three SAS inputs with an account SAS against Azurite |
| App Configuration | HMAC-SHA256 access key | App Configuration access-key connection string | Offline signing and client contract tests |
| App Configuration emulator | None | Loopback HTTP connection string supplied by Aspire | Aspire-managed emulator integration |

The Storage clients now accept precomputed SAS in addition to Shared Key.
Account SAS and container-, queue-, and table-scoped service SAS have emulator
authorization coverage. Table transactions under a table service SAS are not
emulator-verified because Azurite rejects them. Microsoft
Entra credentials are not yet accepted by the service clients.

Each keyless Azurite probe also rejects expired, tampered, and wrong-service
account SAS reads, future-start and HTTPS-only tokens on loopback HTTP, and
confirms a read-only token cannot write. A Table probe showed Azurite accepted
a correctly signed account SAS scoped to the wrong IP; IP restrictions require
live-Azure verification rather than emulator evidence. These negative
account-SAS checks alone do not prove every service-SAS or Azure behavior.

The maintainer confirmed the first-release live-Azure gate complete on
2026-11-06; see the [release checklist](../initial-release-roadmap.md#5-validate-against-live-azure).
That confirmation is separate from the automated evidence listed above:
Azurite proves Storage interoperability with the emulator, while the App
Configuration emulator deliberately does not exercise HMAC authentication.
Use the [testing guide](testing.md#live-azure-tests) for opt-in Azure reruns.

## Azure Storage

Blob, Queue, and Table clients accept a connection string containing an
account name and Base64 account key. They create a service-specific Shared Key
signer and sign every request, including retries. Alternatively, they can
consume a precomputed SAS without receiving an account key.

This is not an OAuth login or token exchange. The client canonicalizes details
from each HTTP request, calculates an HMAC signature with the account key, and
sends the account name and signature in the `Authorization` header. The account
key itself is not sent. Azure verifies the signature using its copy of the key.
Possession of an account key usually grants broad authority over the Storage
account rather than permissions attached to an individual Azure identity.

The standard Azure form derives each service endpoint from the account name:

```text
DefaultEndpointsProtocol=https;AccountName=<account>;AccountKey=<base64-key>;EndpointSuffix=core.windows.net
```

`EndpointSuffix` is optional and defaults to `core.windows.net`. A sovereign
cloud can provide its bare DNS suffix. The same account connection string can
be passed separately to the Blob, Queue, and Table clients.

An explicit service endpoint is also accepted:

```text
AccountName=<account>;AccountKey=<base64-key>;BlobEndpoint=https://<host>[/path]
AccountName=<account>;AccountKey=<base64-key>;QueueEndpoint=https://<host>[/path]
AccountName=<account>;AccountKey=<base64-key>;TableEndpoint=https://<host>[/path]
```

Explicit endpoints support Aspire-managed emulators and custom endpoint
layouts. They must be absolute HTTP or HTTPS URLs with a host and no userinfo,
query string, fragment, or relative path segments. Both Storage Shared Key and
SAS enforce HTTPS by default outside loopback (`localhost`, `127.0.0.1`,
`[::1]`):

- **Production Azure accounts** use HTTPS (`DefaultEndpointsProtocol=https` or
  omitted, which defaults to `https`). Derived `DefaultEndpointsProtocol=http`
  and unopted non-loopback `http://` endpoints are rejected before any request
  is sent.
- **Local loopback emulators** (Aspire-managed Azurite on host loopback, or a
  standalone `azurite` / `docker run -p 10000:10000` instance at
  `http://127.0.0.1:<port>/devstoreaccount1`) work over HTTP without extra
  options.
- **Non-loopback HTTP emulators** (for example, a Docker Compose or Aspire
  container network hostname such as
  `http://azurite:10000/devstoreaccount1`) require an explicit, endpoint-bound
  `allow_http_endpoint` opt-in when constructing the Shared Key client,
  `ConnectionString`, or `Uri`:

```perl
use Azure::SDK::Storage::Blobs;

# Non-Aspire example: talking to Azurite over a Docker container network.
my $client = Azure::SDK::Storage::Blobs->new(
    connection_string   => $ENV{AZURE_STORAGE_CONNECTION_STRING},
    allow_http_endpoint => 'http://azurite:10000/devstoreaccount1',
);
```

Because `allow_http_endpoint` is bound to one normalized HTTP endpoint (scheme,
host, port, and path), a configuration change that switches the connection
string to a remote Azure account over HTTP is still rejected. SAS credentials
do not accept `allow_http_endpoint` and remain HTTPS-only outside loopback.

For account-key rotation, use Azure Storage's two keys: distribute a
connection string using the alternate active key through a secret store,
recreate each client instance, and verify that every consumer has switched
before regenerating the old key. Existing instances retain their signing key;
changing an environment variable does not refresh them. Rotating a key also
invalidates SAS values signed with that key, so plan SAS replacement before
revocation. Never place either key in logs, command arguments, or source.
The SDK does not implement automatic key refresh or Shared Key Lite signing.

Example:

```perl
use Azure::SDK::Storage::Blobs;

my $client = Azure::SDK::Storage::Blobs->new(
    connection_string => $ENV{AZURE_STORAGE_CONNECTION_STRING},
);
```

For each client, substitute its package name and service endpoint:

```perl
use Azure::SDK::Core::Credential::Sas;

my $client = Azure::SDK::Storage::Blobs->new(
  endpoint   => $ENV{BLOB_ENDPOINT},
  credential => Azure::SDK::Core::Credential::Sas->new(
    token => $ENV{BLOB_SAS_TOKEN},
  ),
);

# Alternatively supply one SAS-bearing service endpoint or a SAS connection string.
my $url_client = Azure::SDK::Storage::Blobs->new(
  endpoint => $ENV{BLOB_SAS_SERVICE_URL},
);
my $connection_client = Azure::SDK::Storage::Blobs->new(
  connection_string => $ENV{BLOB_SAS_CONNECTION_STRING},
);
```

The SAS URL must identify the service endpoint (including the account path on
path-style emulators), not a specific blob or queue. A SAS connection string
uses `SharedAccessSignature=...` with the matching `BlobEndpoint`,
`QueueEndpoint`, or `TableEndpoint`; alternatively `AccountName` derives the
standard HTTPS service endpoint. `AccountKey` and `SharedAccessSignature` may
not be combined. Requests using SAS do not add a Shared Key `Authorization`
header. Credentials are bound to the normalized service origin and endpoint
path, re-applied once per retry, and rejected on remote plaintext targets.

Current Storage limitations:

- `AccountName` and `AccountKey` are required only for Shared Key, not SAS.
- `UseDevelopmentStorage=true` is rejected. Supply the explicit service
  endpoint and emulator credentials, preferably through an Aspire reference.
- Anonymous access is not supported, including reads from public Blob
  containers; callers must supply Shared Key or SAS.
- A credential supplied through `Azure::SDK::Core::ClientOptions` does not
  replace the selected constructor credential. Use `credential` alongside
  `endpoint` for SAS.
- Account SAS consumption has Aspire-managed Azurite coverage for every public
  operation, and service SAS for object operations within its scope. Live
  evidence belongs to the separately confirmed release gate; emulator success
  alone is not a production compatibility claim.

## Azure App Configuration

The App Configuration client requires the service's access-key connection
string:

```text
Endpoint=https://<store-host>;Id=<credential-id>;Secret=<base64-secret>
```

For a remote endpoint, the client signs every request with App Configuration's
HMAC-SHA256 scheme. The endpoint must use HTTPS and cannot contain userinfo, a
path other than `/`, a query string, or a fragment.

The `Id` identifies the App Configuration access key. The `Secret` signs a
canonical representation of each request, and the generated signature is sent
in the `Authorization` header. The secret itself is not transmitted. Like a
Storage account key, this is proof of key possession rather than an Entra login
or an Azure RBAC identity.

Example:

```perl
use Azure::SDK::AppConfiguration;

my $client = Azure::SDK::AppConfiguration->new(
    connection_string => $ENV{AZURE_APPCONFIG_CONNECTION_STRING},
);
```

The Aspire-managed App Configuration emulator is a special case. A loopback
HTTP endpoint is treated as an emulator and requests are sent without HMAC.
`Endpoint`, `Id`, and a valid Base64 `Secret` remain syntactically required in
the connection string even though the local request is anonymous. Remote HTTP
endpoints are rejected.

An App Configuration credential supplied through
`Azure::SDK::Core::ClientOptions` is not carried into the service client's
pipeline. Bearer-token authentication is therefore not currently available
through this client.

## Private Endpoints And Network Controls

An Azure private endpoint changes how traffic reaches a service; it does not
replace authentication. The current clients can use a private endpoint when
the running process has the required VNet routing and private DNS resolution.
Authentication remains Storage Shared Key/precomputed SAS or App
Configuration HMAC.

Prefer the normal HTTPS service hostname from the Azure connection string and
configure DNS to resolve it through Private Link. This preserves the hostname
expected by Azure and its TLS certificate. Do not replace it with an IP address
or a `privatelink` hostname unless Azure documents that exact URL for the
service and its certificate covers it.

Storage firewalls, service endpoints, private endpoints, and App Configuration
network access rules are compatible network gates, but this repository has not
yet validated them against live Azure. The SDK does not configure Azure DNS,
VNets, Private Link, or firewall rules.

## Core Primitives Are Not Public Client Options

Core contains these lower-level credential classes:

- `Azure::SDK::Core::Credential::StaticToken` adds a fixed OAuth bearer token.
- `Azure::SDK::Core::Credential::Sas` appends a precomputed SAS query string.
- `Azure::SDK::Core::Credential::SharedKey` provides signing primitives used by
  the Storage-specific policies.

`StaticToken` works in a directly constructed Core pipeline, but no public
service client accepts it as a bearer credential. Blob, Queue, and Table now
accept `Sas` through endpoint-plus-credential; App Configuration does not.
`StaticToken` also does not acquire, cache, or refresh tokens.

## Initial Release Scope

The initial release includes the existing key paths and a second
authentication option for Blob, Queue, and Table: consumption of a precomputed
Storage SAS. "Precomputed" means that Azure portal, Azure CLI, PowerShell, a
reference Azure SDK, or a trusted issuing service created the SAS before the
Perl client received it. The Perl SDK will use the supplied token; it will not
create or sign SAS values in this release.

The implemented public inputs are:

- a Storage endpoint plus `Azure::SDK::Core::Credential::Sas`;
- a SAS-bearing Storage URL; and
- a Storage connection string containing `SharedAccessSignature`.

Initial-release claims for independently generated account SAS and service SAS
require both Aspire-managed Azurite tests and the
[live-Azure release matrix](testing.md#live-azure-release-matrix). User-delegation
SAS, SAS generation, stored access policy management, and Entra credentials
remain later work unless separately implemented and live-tested.

## Not Currently Supported

The public service clients do not currently support:

- Storage SAS generation, stored access policy management, or claims of
  user-delegation SAS compatibility;
- Microsoft Entra ID token acquisition or refresh;
- managed identity or workload identity;
- service principals using client secrets or certificates;
- Azure CLI, Azure Developer CLI, environment, or default credential chains;
- interactive user authentication;
- anonymous production access; or
- App Configuration authentication with an OAuth bearer token.

If an environment disables Storage account keys, a valid precomputed SAS may
still authorize Storage operations where the service permits it. App
Configuration still requires an access key. Private endpoints do not replace
authentication. See the [authentication roadmap](../plans/auth-roadmap/auth-roadmap.md) for
remaining SAS and Microsoft Entra work.

## Secret Handling

- Keep connection strings, account keys, access-key IDs, access-key secrets,
  bearer tokens, and SAS values out of source control and command lines.
- Inject secrets through a secret manager, protected environment variables, or
  Aspire secret parameters and resource references.
- Never log raw connection strings. The connection objects redact secrets when
  stringified, but the original environment value remains sensitive.
- SDK diagnostics redact request queries, and SDK errors do not include SAS
  values. Enabling `Carp::Verbose` or supplying a custom transport can still
  expose constructor arguments or signed request URLs; do not use either with
  production secrets unless their output is protected.
- Recreate the service client after rotating a key; current clients do not
  reload credentials after construction.
- Prefer short-lived, least-privilege precomputed SAS for Storage consumers
  when its permissions cover the required operations. Account/access keys
  grant broader and longer-lived authority; Entra support remains planned.

## Release Position

Today, the three Storage public clients accept Shared Key and precomputed SAS
inputs. Shared Key and account SAS have Aspire-managed emulator evidence for
every public operation, and service SAS for in-scope object operations. The
first-release live-Azure gate is maintainer-confirmed complete, not newly
verified by this documentation update.
It must not claim SAS generation, user-delegation SAS, managed
identity, `DefaultAzureCredential`, general Microsoft Entra authentication, or
validated Private Link integration until those paths pass their own gates.
