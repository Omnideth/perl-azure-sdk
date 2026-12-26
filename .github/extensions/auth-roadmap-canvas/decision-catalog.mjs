// Structured decision catalog for the Perl Azure SDK Authentication Roadmap.
// Each decision contains visual architecture diagram specs (boxes, groups, edges)
// for every chosen, not-chosen, or open-proposal option, plus official Azure SDK comparisons.

export const DECISIONS = [
  {
    id: 'step-1',
    step: 1,
    gateCode: 'Step 1',
    title: 'Authentication Category Separation',
    state: 'locked',
    summary: 'Keep Shared Key/HMAC, SAS delegation, and Entra OAuth 2.0 as three distinct public categories instead of one generic credential interface.',
    sdkComparison: [
      { sdk: '.NET', note: 'Separate StorageSharedKeyCredential, AzureSasCredential, and TokenCredential' },
      { sdk: 'Python', note: 'Separate account_key / AzureSasCredential / TokenCredential types' },
      { sdk: 'Rust', note: 'Explicit TokenCredential trait distinct from shared key / SAS' },
      { sdk: 'Go', note: 'Separate SharedKeyCredential, SAS URLs, and azcore.TokenCredential' },
    ],
    options: [
      {
        id: 'opt-a',
        verdict: 'chosen',
        label: 'Three Distinct Auth Categories',
        tagline: 'Dedicated Shared Key, SAS, and Entra TokenCredential contracts',
        reasons: [
          'Preserves incompatible invariants: HMAC canonicalization, SAS query binding, and OAuth token/CAE lifecycles.',
          'Keeps service-specific scopes and canonicalization outside generic credentials.',
          'Matches every official Azure SDK boundary cleanly.',
        ],
        diagram: {
          width: 480,
          height: 205,
          nodes: [
            { id: 'k', x: 14, y: 18, w: 120, h: 42, title: 'Service Key', sub: 'SecretString', tone: 'neutral' },
            { id: 'hmac', x: 168, y: 18, w: 130, h: 42, title: 'HMAC Signer', sub: 'Per-try Authz', tone: 'chosen' },
            { id: 'sas', x: 168, y: 80, w: 130, h: 42, title: 'SAS Credential', sub: 'Bounded query', tone: 'chosen' },
            { id: 'oidc', x: 14, y: 142, w: 120, h: 42, title: 'Entra / OIDC', sub: 'TokenCredential', tone: 'accent' },
            { id: 'bearer', x: 168, y: 142, w: 130, h: 42, title: 'Bearer Policy', sub: 'Opaque JWT + CAE', tone: 'chosen' },
            { id: 'svc', x: 344, y: 74, w: 122, h: 56, title: 'Azure Service', sub: 'RBAC / Key / SAS', tone: 'accent' },
          ],
          edges: [
            { from: 'k', to: 'hmac', label: 'sign' },
            { from: 'k', to: 'sas', label: 'delegate' },
            { from: 'oidc', to: 'bearer', label: 'token' },
            { from: 'hmac', to: 'svc' },
            { from: 'sas', to: 'svc' },
            { from: 'bearer', to: 'svc' },
            { from: 'svc', to: 'bearer', label: '401 claims', dashed: true, curve: 34 },
          ],
        },
      },
      {
        id: 'opt-b',
        verdict: 'rejected',
        label: 'Single Generic Credential Interface',
        tagline: 'Force Shared Key, SAS, and OAuth through one apply($req) contract',
        reasons: [
          'Rejected: Shared Key needs service canonicalization, SAS binds query/endpoint, OAuth needs service scopes + 401 CAE retry.',
          'Leaks service-specific behavior into Core or forces unsafe runtime type branching.',
        ],
        diagram: {
          width: 480,
          height: 205,
          nodes: [
            { id: 'all', x: 18, y: 74, w: 130, h: 54, title: 'Key / SAS / OAuth', sub: 'Mixed inputs', tone: 'muted' },
            { id: 'one', x: 185, y: 66, w: 130, h: 70, title: 'Generic Credential', sub: 'apply($req) only', tone: 'rejected' },
            { id: 'svc', x: 350, y: 74, w: 116, h: 54, title: 'Azure Service', sub: '401 CAE broken', tone: 'rejected' },
          ],
          edges: [
            { from: 'all', to: 'one', label: 'forced' },
            { from: 'one', to: 'svc', label: 'no scopes/CAE', crossed: true },
          ],
        },
      },
    ],
  },
  {
    id: 'gate-2.1',
    step: 2,
    gateCode: 'Gate 2.1',
    title: 'Identity Namespace & Distribution Layout',
    state: 'locked',
    summary: 'Ship Azure::SDK::Identity::* inside the single Azure-SDK distribution with shared token contracts in Azure::SDK::Core.',
    sdkComparison: [
      { sdk: '.NET', note: 'Azure.Core + separate Azure.Identity NuGet package' },
      { sdk: 'Python', note: 'azure-core + separate azure-identity PyPI package' },
      { sdk: 'Rust', note: 'azure_core + separate azure_identity crate' },
      { sdk: 'Go', note: 'azcore + separate azidentity Go module' },
      { sdk: 'Perl (Chosen)', note: 'Same Core/Identity module boundary inside one Azure-SDK CPAN dist for v1; split only if independent demand appears' },
    ],
    options: [
      {
        id: 'opt-a',
        verdict: 'chosen',
        label: 'Azure::SDK::Identity::* inside Azure-SDK',
        tagline: 'One CPAN distribution, clean internal Core/Identity boundary',
        reasons: [
          'Matches repository single-distribution baseline (Azure-SDK) with zero split-release overhead.',
          'Avoids premature PAUSE namespace claims on top-level Azure::Identity.',
          'Preserves exact Azure.Core / Azure.Identity code separation so a future split stays clean.',
        ],
        diagram: {
          width: 480,
          height: 205,
          groups: [
            { x: 14, y: 14, w: 452, h: 176, title: 'CPAN Distribution: Azure-SDK (single release)', tone: 'chosen' },
          ],
          nodes: [
            { id: 'core', x: 34, y: 56, w: 126, h: 52, title: 'Azure::SDK::Core', sub: 'TokenCredential', tone: 'chosen' },
            { id: 'id', x: 184, y: 56, w: 136, h: 52, title: 'Azure::SDK::Identity', sub: 'Providers & Chain', tone: 'chosen' },
            { id: 'svc', x: 342, y: 56, w: 108, h: 52, title: 'Storage / AppCfg', sub: 'Service Clients', tone: 'accent' },
            { id: 'pause', x: 125, y: 130, w: 230, h: 40, title: 'Owned Azure::SDK::* namespace', sub: 'Zero PAUSE collision risk', tone: 'neutral' },
          ],
          edges: [
            { from: 'id', to: 'core', label: 'implements' },
            { from: 'svc', to: 'core', label: 'uses' },
          ],
        },
      },
      {
        id: 'opt-b',
        verdict: 'rejected',
        label: 'Separate Azure-Identity CPAN Dist',
        tagline: 'Top-level Azure::Identity::* released independently in v1',
        reasons: [
          'Rejected for v1: adds PAUSE namespace claim risk and coordinated multi-dist release overhead.',
          'No demonstrated independent consumer demand outside Azure-SDK yet.',
          'Revisit condition: revisit only if external Perl packages need standalone Identity releases.',
        ],
        diagram: {
          width: 480,
          height: 205,
          groups: [
            { x: 14, y: 16, w: 208, h: 118, title: 'Dist 1: Azure-SDK', tone: 'muted' },
            { x: 256, y: 16, w: 210, h: 118, title: 'Dist 2: Azure-Identity', tone: 'rejected' },
          ],
          nodes: [
            { id: 'core', x: 32, y: 56, w: 172, h: 56, title: 'Azure::SDK::Core', sub: 'Version coupling', tone: 'muted' },
            { id: 'id', x: 274, y: 56, w: 174, h: 56, title: 'Azure::Identity::*', sub: 'New PAUSE namespace', tone: 'rejected' },
            { id: 'pain', x: 96, y: 148, w: 288, h: 42, title: 'Split-release & PAUSE overhead in v1', sub: 'Deferred until demand exists', tone: 'rejected' },
          ],
          edges: [
            { from: 'id', to: 'core', label: 'lockstep?', crossed: true },
          ],
        },
      },
    ],
  },
  {
    id: 'gate-2.2',
    step: 2,
    gateCode: 'Gate 2.2',
    title: 'Core TokenCredential & AccessToken Contract',
    state: 'locked',
    summary: 'Core-owned TokenCredential->get_token($context) with explicit TokenRequestContext and SecretString-backed AccessToken (Bearer-only in v1 policy).',
    sdkComparison: [
      { sdk: '.NET', note: 'TokenCredential.GetToken(TokenRequestContext) -> AccessToken (supports token_type/PoP metadata)' },
      { sdk: 'Python', note: 'get_token(*scopes, claims=..., tenant_id=...) -> AccessToken; standard policy is Bearer-only' },
      { sdk: 'Rust', note: 'TokenCredential::get_token(&[&str], Option<TokenRequestOptions>) -> AccessToken' },
      { sdk: 'Go', note: 'TokenCredential.GetToken(ctx, policy.TokenRequestOptions) -> AccessToken' },
    ],
    options: [
      {
        id: 'opt-a',
        verdict: 'chosen',
        label: 'Explicit TokenRequestContext + AccessToken',
        tagline: 'get_token($context) -> AccessToken(SecretString, expires_on, refresh_on, token_type=Bearer)',
        reasons: [
          'Extensible & normalizable request object (.NET/Go style) carrying scopes, optional claims (CAE), and tenant_id.',
          'Token wrapped in SecretString; timestamps use UTC epoch seconds; optional refresh_on supports proactive refresh.',
          'Records token_type (default Bearer) for future schemes while v1 Bearer policy rejects non-Bearer schemes.',
        ],
        diagram: {
          width: 480,
          height: 205,
          nodes: [
            { id: 'ctx', x: 14, y: 26, w: 140, h: 78, title: 'TokenRequestContext', sub: 'scopes, claims?, tenant?', tone: 'chosen' },
            { id: 'cred', x: 178, y: 36, w: 124, h: 58, title: 'TokenCredential', sub: 'get_token($ctx)', tone: 'accent' },
            { id: 'tok', x: 326, y: 18, w: 140, h: 92, title: 'AccessToken', sub: 'SecretString + epoch\nrefresh_on? + Bearer', tone: 'chosen' },
            { id: 'pol', x: 142, y: 138, w: 200, h: 48, title: 'v1 BearerToken Policy', sub: 'Accepts Bearer only (no fake PoP)', tone: 'chosen' },
          ],
          edges: [
            { from: 'ctx', to: 'cred', label: 'in' },
            { from: 'cred', to: 'tok', label: 'returns' },
            { from: 'tok', to: 'pol', label: 'verify scheme' },
          ],
        },
      },
      {
        id: 'opt-b',
        verdict: 'rejected',
        label: 'Overload Core::Credential->apply($req) or Bare Kwargs',
        tagline: 'Reuse existing request mutator or accept unvalidated keyword args / arbitrary schemes',
        reasons: [
          'Rejected (apply): request mutator cannot accept service-owned scopes or drive 401 CAE claims challenges.',
          'Rejected (bare kwargs): harder to normalize into cache keys and extend cleanly compared to an explicit context class.',
          'Rejected (arbitrary token_type): advertising unimplemented PoP schemes would mislead callers.',
        ],
        diagram: {
          width: 480,
          height: 205,
          nodes: [
            { id: 'a1', x: 18, y: 24, w: 204, h: 66, title: 'Credential->apply($req)', sub: 'No scope input / no CAE retry', tone: 'rejected' },
            { id: 'a2', x: 256, y: 24, w: 204, h: 66, title: 'Bare *scopes kwargs', sub: 'Ad-hoc normalization', tone: 'rejected' },
            { id: 'a3', x: 112, y: 120, w: 256, h: 64, title: 'Allow any token_type in v1', sub: 'Implies unimplemented PoP support', tone: 'rejected' },
          ],
          edges: [],
        },
      },
    ],
  },
  {
    id: 'gate-2.3',
    step: 2,
    gateCode: 'Gate 2.3',
    title: 'Token Caching, Refresh Skew & Fork Safety',
    state: 'locked',
    summary: 'Single per-credential in-memory cache keyed by normalized (tenant, scopes, claims), honoring refresh_on or 5-min skew, with $$ PID invalidation after fork().',
    sdkComparison: [
      { sdk: '.NET', note: 'Provider-owned cache (MSAL + internal cache) with optional TokenCachePersistenceOptions' },
      { sdk: 'Python', note: 'Provider MSAL cache + BearerTokenCredentialPolicy 5-min skew window' },
      { sdk: 'Rust / Go', note: 'Per-credential in-memory token cache with expiry window & concurrency safety' },
      { sdk: 'Perl (Chosen)', note: 'Provider-owned in-memory cache + Python 5-min skew + $$ PID reset; zero fake ithread locks or implicit disk persistence' },
    ],
    options: [
      {
        id: 'opt-a',
        verdict: 'chosen',
        label: 'Per-Credential Memory Cache + $$ PID Check',
        tagline: 'Normalized key, refresh_on / 5m skew, no stale fallback, fork-safe',
        reasons: [
          'Provider owns cache behind stable get_token($ctx) so multiple clients sharing one credential share cached tokens.',
          'Honors refresh_on first, else 5-minute skew before expires_on; never serves expired/stale tokens.',
          'Compares $$ (PID) on lookup to discard inherited parent tokens after fork(); no fake thread locks or disk secrets.',
        ],
        diagram: {
          width: 480,
          height: 205,
          nodes: [
            { id: 'key', x: 14, y: 24, w: 136, h: 58, title: 'Normalized Key', sub: '(tenant, sorted scopes,\nclaims)', tone: 'chosen' },
            { id: 'pid', x: 174, y: 24, w: 130, h: 58, title: 'PID Guard ($$)', sub: 'Reset on fork()', tone: 'accent' },
            { id: 'skew', x: 328, y: 24, w: 138, h: 58, title: 'Freshness Check', sub: 'refresh_on || exp-300s', tone: 'chosen' },
            { id: 'hit', x: 76, y: 128, w: 142, h: 52, title: 'Cache Hit', sub: 'Return SecretString', tone: 'chosen' },
            { id: 'miss', x: 262, y: 128, w: 162, h: 52, title: 'Acquire Fresh Token', sub: 'No stale fallback', tone: 'accent' },
          ],
          edges: [
            { from: 'key', to: 'pid' },
            { from: 'pid', to: 'skew', label: 'same PID' },
            { from: 'skew', to: 'hit', label: 'fresh' },
            { from: 'skew', to: 'miss', label: 'stale/fork' },
          ],
        },
      },
      {
        id: 'opt-b',
        verdict: 'rejected',
        label: 'Policy-Only / Persistent Disk / ithread Shared Cache',
        tagline: 'Cache in Bearer policy, write tokens to disk, or add mutexes for Perl ithreads',
        reasons: [
          'Rejected (policy-only): two clients sharing one credential fetch duplicate tokens.',
          'Rejected (disk persistence in v1): expands secret-at-rest risk with no Perl MSAL/keychain stack.',
          'Rejected (ithread locks): Perl 5.42 core class objects are not safely ithread-shareable; mutexes create false safety.',
        ],
        diagram: {
          width: 480,
          height: 205,
          nodes: [
            { id: 'p', x: 16, y: 24, w: 138, h: 68, title: 'Policy-Only Cache', sub: 'No cross-client reuse', tone: 'rejected' },
            { id: 'd', x: 171, y: 24, w: 138, h: 68, title: 'Implicit Disk Cache', sub: 'Secret-at-rest risk', tone: 'rejected' },
            { id: 't', x: 326, y: 24, w: 138, h: 68, title: 'Fake Thread Mutex', sub: 'class !ithread-safe', tone: 'rejected' },
            { id: 'note', x: 64, y: 126, w: 352, h: 52, title: 'Future Extension Still Open', sub: 'Shared/explicit-persistent adapter can sit behind get_token later', tone: 'neutral' },
          ],
          edges: [],
        },
      },
    ],
  },
  {
    id: 'gate-2.4',
    step: 2,
    gateCode: 'Gate 2.4',
    title: 'Initial Entra v1 Credential Slice',
    state: 'locked',
    summary: 'LOCKED (Option A): Ship zero-new-XS-dependency providers first and defer ClientCertificateCredential to Phase 2 / post-v1, failing fast if certificate env vars are configured.',
    sdkComparison: [
      { sdk: 'Rust', note: 'Ships narrow zero-bloat hosted + dev-tool credential set first (no heavy cert stack initially)' },
      { sdk: '.NET / Python', note: 'Include ClientCertificateCredential because MSAL / OS crypto / cryptography wheels are already present' },
      { sdk: 'JS/TS / Java', note: 'Include ClientCertificateCredential using built-in Node crypto / JDK KeyStore' },
      { sdk: 'Go', note: 'Includes ClientCertificateCredential using Go stdlib crypto/x509 (zero C/XS build risk)' },
    ],
    options: [
      {
        id: 'opt-a',
        verdict: 'chosen',
        label: 'Zero-New-XS v1 Slice (Defer ClientCertificate to Phase 2)',
        tagline: 'ClientSecret, WorkloadIdentity, Environment, ManagedIdentity, CLI; fail fast on cert env vars',
        reasons: [
          'Zero new XS/C compilation dependencies — keeps Windows/Linux/macOS CPAN installs friction-free and needs no CSPRNG wiring in v1.',
          'Covers secretless production (WorkloadIdentity + ManagedIdentity), CI (ClientSecret), and local dev (CLI); EnvironmentCredential owns service-principal env vars while WorkloadIdentityCredential owns AZURE_FEDERATED_TOKEN_FILE (matching all official SDKs).',
          'Fail-fast rule: if AZURE_CLIENT_CERTIFICATE_PATH is configured, EnvironmentCredential throws a terminal AuthenticationFailedError (never silently falling through to ManagedIdentity/CLI) explaining Perl lacks a stdlib X.509/PKCS#12 API and review is ongoing for the smallest dependency to add.',
          'Defers Gate 2.5 (Certificate Crypto Backend) to Phase 2 / post-v1.',
        ],
        diagram: {
          width: 480,
          height: 205,
          groups: [
            { x: 14, y: 14, w: 298, h: 176, title: 'v1 Entra Slice (Zero New XS)', tone: 'chosen' },
            { x: 326, y: 14, w: 140, h: 176, title: 'Phase 2 / Post-v1', tone: 'neutral' },
          ],
          nodes: [
            { id: 'cs', x: 28, y: 50, w: 130, h: 40, title: 'ClientSecret', sub: 'HTTP::Tiny + JSON', tone: 'chosen' },
            { id: 'wi', x: 168, y: 50, w: 130, h: 40, title: 'WorkloadIdentity', sub: 'Projected OIDC file', tone: 'chosen' },
            { id: 'mi', x: 28, y: 102, w: 130, h: 40, title: 'ManagedIdentity', sub: 'IMDS / AppService', tone: 'chosen' },
            { id: 'cli', x: 168, y: 102, w: 130, h: 40, title: 'Env + CLI (az/azd)', sub: 'Fail fast on cert env', tone: 'chosen' },
            { id: 'cert', x: 338, y: 74, w: 116, h: 66, title: 'ClientCertificate', sub: 'Phase 2 · Gate 2.5\ndep review ongoing', tone: 'neutral' },
          ],
          edges: [],
        },
      },
      {
        id: 'opt-b',
        verdict: 'rejected',
        label: 'Include ClientCertificateCredential in v1',
        tagline: 'Ship PEM/PFX certificate assertion signing in the first Entra release',
        reasons: [
          'Rejected for v1: pulls Gate 2.5 back into v1 and blocks initial Entra delivery on OpenSSL 3.x / PKCS#12 verification across Windows & Linux.',
          'Increases v1 security surface (private keys, passphrases, X.509 thumbprints, SN+I x5c chains, CSPRNG jti) before zero-new-XS providers ship.',
          'Revisit in Phase 2 once smallest maintained X.509/PKCS#12 dependency is vetted on Windows & Linux.',
        ],
        diagram: {
          width: 480,
          height: 205,
          groups: [
            { x: 14, y: 14, w: 452, h: 176, title: 'v1 Entra Slice (Includes Cert Crypto)', tone: 'rejected' },
          ],
          nodes: [
            { id: 'base', x: 28, y: 56, w: 168, h: 52, title: 'Core 5 Providers', sub: 'Secret, WI, MI, Env, CLI', tone: 'muted' },
            { id: 'cert', x: 218, y: 56, w: 120, h: 52, title: 'ClientCertificate', sub: 'PEM / PKCS#12', tone: 'rejected' },
            { id: 'g25', x: 356, y: 56, w: 98, h: 52, title: 'Gate 2.5', sub: 'Blocks v1', tone: 'rejected' },
            { id: 'win', x: 112, y: 132, w: 256, h: 42, title: 'Blocks v1 on Win32 + Linux PKCS#12 & x5c', sub: 'Deferred to Phase 2', tone: 'rejected' },
          ],
          edges: [
            { from: 'cert', to: 'g25', label: 'requires' },
          ],
        },
      },
    ],
  },
  {
    id: 'gate-2.5',
    step: 2,
    gateCode: 'Phase 2 · Gate 2.5',
    title: 'Certificate Crypto Backend (Deferred to Phase 2 / Post-v1)',
    state: 'deferred',
    phase: 'Phase 2 / Post-v1',
    summary: 'DEFERRED TO PHASE 2 / POST-V1 (due to Gate 2.4 Option A): Verified symbol inspection of Net::SSLeay (1.94/1.96) shows PEM/PKCS#12/X509_digest/x5c/RAND_bytes are present, but raw JWT signing (EVP_DigestSign*/RSA_sign) is absent. Phase 2 will pair Net::SSLeay with CryptX or Crypt::OpenSSL::RSA.',
    sdkComparison: [
      { sdk: '.NET', note: 'System.Security.Cryptography.X509Certificates (OS/OpenSSL built-in)' },
      { sdk: 'Python', note: 'cryptography (OpenSSL/Rust wheel) for PEM/PKCS#12 + RS256' },
      { sdk: 'JS/TS / Java', note: 'Node built-in crypto / JDK KeyStore + java.security' },
      { sdk: 'Go', note: 'Standard library crypto/x509 + crypto/rsa' },
      { sdk: 'Rust', note: 'RustCrypto / openssl crates behind optional feature' },
    ],
    options: [
      {
        id: 'opt-a',
        verdict: 'proposed',
        label: 'Phase 2 Candidate A: Net::SSLeay + CryptX (RS256/PS256/ES256)',
        tagline: 'Net::SSLeay handles PEM/PKCS#12/x5t#S256/x5c/RAND_bytes; CryptX signs JWT assertions',
        reasons: [
          'Verified symbol check: Net::SSLeay (1.94/1.96) already parses PEM/PKCS#12 (P_PKCS12_load_file), X509_digest, x5c, and RAND_bytes, but exposes no EVP_DigestSign*/RSA_sign API.',
          'Pairing Net::SSLeay with CryptX (optionally as recommends) adds RS256/PS256/ES256 signing cleanly without a second PKCS#12 library.',
          'Phase 2 spike required: verify Win32 + Linux XS install weight and OpenSSL 3.x legacy RC2/3DES PKCS#12 handling.',
        ],
        diagram: {
          width: 480,
          height: 205,
          nodes: [
            { id: 'cc', x: 16, y: 66, w: 126, h: 64, title: 'ClientCertificate', sub: 'JWT assertion\nx5t#S256 / x5c', tone: 'chosen' },
            { id: 'ssl', x: 174, y: 28, w: 136, h: 56, title: 'Net::SSLeay (1.94+)', sub: 'PEM + PKCS#12 + x5c\n(no JWT sign API)', tone: 'chosen' },
            { id: 'cx', x: 174, y: 116, w: 136, h: 56, title: 'CryptX (Phase 2)', sub: 'RS256 / PS256 / ES256', tone: 'accent' },
            { id: 'ok', x: 340, y: 66, w: 124, h: 64, title: 'Phase 2 Spike', sub: 'Win32 + Linux\nOpenSSL 3 PFX', tone: 'neutral' },
          ],
          edges: [
            { from: 'cc', to: 'ssl', label: 'parse' },
            { from: 'cc', to: 'cx', label: 'sign' },
            { from: 'ssl', to: 'ok' },
            { from: 'cx', to: 'ok' },
          ],
        },
      },
      {
        id: 'opt-b',
        verdict: 'alternative',
        label: 'Phase 2 Candidate B: Net::SSLeay + Crypt::OpenSSL::RSA',
        tagline: 'Lighter RS256-only OpenSSL signing partner paired with Net::SSLeay',
        reasons: [
          'Smaller XS footprint than CryptX when RS256 is sufficient for Entra client assertions.',
          'Reuses system OpenSSL already linked by Net::SSLeay.',
          'Tradeoff: RS256-only (no PS256/ES256); verify Strawberry Perl / Windows build reliability in Phase 2.',
        ],
        diagram: {
          width: 480,
          height: 205,
          nodes: [
            { id: 'cc', x: 16, y: 66, w: 126, h: 64, title: 'ClientCertificate', sub: 'PEM / PFX', tone: 'warn' },
            { id: 'ssl', x: 178, y: 26, w: 134, h: 56, title: 'Net::SSLeay', sub: 'PEM + PKCS#12 + x5c', tone: 'chosen' },
            { id: 'rsa', x: 178, y: 118, w: 134, h: 56, title: 'Crypt::OpenSSL::RSA', sub: 'RS256 signing only', tone: 'warn' },
            { id: 'risk', x: 344, y: 66, w: 120, h: 64, title: 'Win32 Check', sub: 'Smaller XS, RS256 only', tone: 'neutral' },
          ],
          edges: [
            { from: 'cc', to: 'ssl' },
            { from: 'cc', to: 'rsa' },
            { from: 'ssl', to: 'risk' },
            { from: 'rsa', to: 'risk' },
          ],
        },
      },
      {
        id: 'opt-c',
        verdict: 'rejected',
        label: 'Not Allowed: Hand-Rolled Crypto / JWT Signing',
        tagline: 'Implement ASN.1/X.509/RSA signing in custom SDK Perl code',
        reasons: [
          'Explicitly rejected in plan 03: reimplementing certificate or JWT crypto in SDK code is not an option.',
        ],
        diagram: {
          width: 480,
          height: 150,
          nodes: [
            { id: 'no', x: 96, y: 42, w: 288, h: 66, title: 'Custom Perl ASN.1 / RSA Crypto', sub: 'Forbidden — high vulnerability risk', tone: 'rejected' },
          ],
          edges: [],
        },
      },
    ],
  },
  {
    id: 'gate-2.6',
    step: 2,
    gateCode: 'Gate 2.6',
    title: 'ClientOptions->credential vs Constructor Precedence',
    state: 'locked',
    summary: 'LOCKED (Option A): Strictly reject ClientOptions->credential on service clients so no client ever silently drops or mis-scopes a credential.',
    sdkComparison: [
      { sdk: '.NET', note: 'Credential passed explicitly to Client(uri, credential, options); ClientOptions never carries credential' },
      { sdk: 'Python', note: 'Client(endpoint, credential=...) explicit argument; rejects conflicting connection_string + credential' },
      { sdk: 'JS/TS / Java', note: 'Explicit constructor parameter; CommonClientOptions / ClientOptions never carry credential' },
      { sdk: 'Rust / Go', note: 'Explicit constructor parameter; ClientOptions carries transport/retry/logging only' },
    ],
    options: [
      {
        id: 'opt-a',
        verdict: 'chosen',
        label: 'Strict Rejection On Service Clients',
        tagline: 'Service clients always croak if ClientOptions->credential is set; pass credential to constructor',
        reasons: [
          'Matches all 6 official Azure SDKs (.NET, Python, JS/TS, Java, Go, Rust) — credentials belong on the client constructor, never shared ClientOptions.',
          'Fixes Step 4 prerequisite bug where Blobs/Queues/Tables overwrite and AppConfiguration silently drops $options->credential.',
          'Keeps ClientOptions->credential working strictly for low-level Azure::SDK::Core apply credentials (and rejects TokenCredential there because Core has no service scopes).',
        ],
        diagram: {
          width: 480,
          height: 195,
          nodes: [
            { id: 'c1', x: 16, y: 24, w: 146, h: 52, title: 'Constructor Input', sub: 'conn_str OR credential', tone: 'accent' },
            { id: 'c2', x: 16, y: 112, w: 146, h: 52, title: 'ClientOptions', sub: 'credential => defined?', tone: 'accent' },
            { id: 'chk', x: 196, y: 66, w: 120, h: 56, title: 'Service Guard', sub: 'Reject options cred', tone: 'chosen' },
            { id: 'err', x: 348, y: 24, w: 116, h: 52, title: 'Croak Fast', sub: 'Use constructor arg', tone: 'chosen' },
            { id: 'ok', x: 348, y: 112, w: 116, h: 52, title: 'Single Auth', sub: 'Unambiguous', tone: 'chosen' },
          ],
          edges: [
            { from: 'c1', to: 'chk' },
            { from: 'c2', to: 'chk' },
            { from: 'chk', to: 'err', label: 'options cred' },
            { from: 'chk', to: 'ok', label: 'constructor only' },
          ],
        },
      },
      {
        id: 'opt-b',
        verdict: 'rejected',
        label: 'Precedence Override (Constructor Wins)',
        tagline: 'Silently override ClientOptions->credential when constructor arg is present',
        reasons: [
          'Rejected: silently masks misconfigured credentials and can authenticate against Azure with the wrong identity.',
          'Diverges from all 6 official Azure SDKs where ClientOptions does not carry credentials.',
        ],
        diagram: {
          width: 480,
          height: 195,
          nodes: [
            { id: 'c1', x: 16, y: 28, w: 146, h: 50, title: 'Constructor Auth', sub: 'Shared Key / SAS', tone: 'warn' },
            { id: 'c2', x: 16, y: 112, w: 146, h: 50, title: 'ClientOptions', sub: 'Entra credential', tone: 'muted' },
            { id: 'drop', x: 196, y: 68, w: 126, h: 56, title: 'Silent Override', sub: 'Drops options cred', tone: 'rejected' },
            { id: 'risk', x: 350, y: 68, w: 114, h: 56, title: 'Wrong Identity?', sub: 'No warning raised', tone: 'rejected' },
          ],
          edges: [
            { from: 'c1', to: 'drop', label: 'wins' },
            { from: 'c2', to: 'drop', label: 'ignored', crossed: true },
            { from: 'drop', to: 'risk' },
          ],
        },
      },
    ],
  },
  {
    id: 'gate-2.7',
    step: 2,
    gateCode: 'Gate 2.7',
    title: 'Identity Error Taxonomy & Service Retry Boundary',
    state: 'locked',
    summary: 'LOCKED (Option A): Standalone Core::AuthenticationError base (NO raw body field) + 2-tier public CredentialUnavailableError / AuthenticationFailedError + internal identity-pipeline HTTP retries + Step 4 Core::Policy::Retry terminal guard.',
    sdkComparison: [
      { sdk: '.NET', note: '2-tier CredentialUnavailableException vs AuthenticationFailedException (sibling to RequestFailedException); pipeline retries transient HTTP internally' },
      { sdk: 'JS/TS', note: '2-tier CredentialUnavailableError vs AuthenticationError + AggregateAuthenticationError (sibling to RestError); pipeline retries transient HTTP internally' },
      { sdk: 'Java', note: '2-tier CredentialUnavailableException vs ClientAuthenticationException (sibling to HttpResponseException); MSAL4J retries transient HTTP internally' },
      { sdk: 'Go', note: '2-tier internal credentialUnavailableError sentinel vs AuthenticationFailedError (sibling to ResponseError); azcore retries transient HTTP internally' },
      { sdk: 'Rust', note: 'azure_core::Error separates ErrorKind::Credential from ErrorKind::HttpResponse; transport retries transient HTTP internally' },
      { sdk: 'Python', note: '2-tier CredentialUnavailableError < ClientAuthenticationError + internal pipeline retry, but uniquely subclasses HttpResponseError' },
    ],
    options: [
      {
        id: 'opt-a',
        verdict: 'chosen',
        label: 'Standalone Core::AuthenticationError + 2-Tier Public + Internal Pipeline Retry',
        tagline: 'No Core::Error inheritance (no body slot) · CredentialUnavailableError + AuthenticationFailedError · Step 4 Retry.pm guard',
        reasons: [
          'Matches 6-of-6 official SDKs on 2-tier public exceptions + internal identity-pipeline HTTP retries (no public TransientAuthenticationError).',
          'Matches 5-of-6 official SDKs (.NET, JS/TS, Java, Go, Rust) by keeping auth errors separate from REST HTTP response errors (Python is the sole exception).',
          'Structurally impossible to leak token-endpoint response bodies via ->body (field does not exist), and REST catch blocks checking Core::Error never accidentally swallow auth errors.',
          'Step 4 updates Core::Policy::Retry to treat Core::AuthenticationError as terminal alongside Core::Error (zero Core->Identity reverse dependency).',
        ],
        diagram: {
          width: 480,
          height: 215,
          groups: [
            { x: 14, y: 12, w: 222, h: 190, title: 'Locked: Core Base (No body)', tone: 'chosen' },
            { x: 252, y: 12, w: 214, h: 190, title: 'Runtime Behavior', tone: 'accent' },
          ],
          nodes: [
            { id: 'base', x: 26, y: 42, w: 198, h: 40, title: 'Core::AuthenticationError', sub: 'Standalone · NO body field', tone: 'chosen' },
            { id: 'u', x: 26, y: 94, w: 198, h: 42, title: 'CredentialUnavailableError', sub: 'Env / host / CLI absent', tone: 'neutral' },
            { id: 'f', x: 26, y: 148, w: 198, h: 42, title: 'AuthenticationFailedError', sub: 'AADSTS / exhausted transient', tone: 'rejected' },
            { id: 'idretry', x: 264, y: 42, w: 190, h: 42, title: 'Identity HTTP Pipeline', sub: 'Retries 429/5xx/IMDS 404,410', tone: 'accent' },
            { id: 'u2', x: 264, y: 94, w: 190, h: 42, title: 'Chain: Continue Next', sub: 'Try next provider', tone: 'chosen' },
            { id: 'f2', x: 264, y: 148, w: 190, h: 42, title: 'Retry.pm Guard: Fail Fast', sub: 'Separate from Core::Error', tone: 'chosen' },
          ],
          edges: [
            { from: 'idretry', to: 'f', label: 'exhausted', dashed: true },
            { from: 'u', to: 'u2' },
            { from: 'f', to: 'f2' },
          ],
        },
      },
      {
        id: 'opt-b',
        verdict: 'rejected',
        label: ':isa(Core::Error) + 3-Tier Public (Copilot App Alternative)',
        tagline: 'Core::AuthenticationError (:isa Core::Error) · Unavailable + TransientAuthenticationError + Failed · zero Retry.pm edit',
        reasons: [
          'Rejected (Inheritance): inherits Core::Error->body slot (relies on runtime redaction instead of structural absence) and mixes auth failures into Core::Error REST catch blocks (only Python does this).',
          'Rejected (3-Tier): exposes public TransientAuthenticationError, absent from all 6 official Azure SDKs.',
        ],
        diagram: {
          width: 480,
          height: 215,
          groups: [
            { x: 14, y: 12, w: 222, h: 190, title: 'Rejected (:isa Core::Error)', tone: 'rejected' },
            { x: 252, y: 12, w: 214, h: 190, title: 'Rejection Reasons', tone: 'neutral' },
          ],
          nodes: [
            { id: 'ce', x: 26, y: 38, w: 198, h: 36, title: 'Core::Error -> AuthError', sub: 'Inherits body + log_safe', tone: 'muted' },
            { id: 'u', x: 26, y: 82, w: 198, h: 34, title: 'CredentialUnavailableError', sub: 'Chain continues', tone: 'muted' },
            { id: 't', x: 26, y: 122, w: 198, h: 34, title: 'TransientAuthenticationError', sub: '3rd public class', tone: 'rejected' },
            { id: 'f', x: 26, y: 162, w: 198, h: 34, title: 'AuthenticationFailedError', sub: 'Terminal fail fast', tone: 'muted' },
            { id: 'p1', x: 264, y: 44, w: 190, h: 52, title: 'Pro: Zero Retry.pm Edit', sub: 'Already terminal via Core::Error', tone: 'muted' },
            { id: 'c1', x: 264, y: 118, w: 190, h: 66, title: 'Rejected: body + 3rd class', sub: 'REST catch mixing + non-SDK\nTransientAuthenticationError', tone: 'rejected' },
          ],
          edges: [
            { from: 'ce', to: 'p1' },
            { from: 't', to: 'c1' },
          ],
        },
      },
      {
        id: 'opt-c',
        verdict: 'rejected',
        label: 'Hybrid: Standalone Core::AuthenticationError + 3-Tier Public',
        tagline: 'No Core::Error body slot + Step 4 Retry.pm guard, with public TransientAuthenticationError',
        reasons: [
          'Rejected: adds a 3rd public exception class absent from all 6 official Azure SDKs (.NET, Python, JS/TS, Java, Go, Rust); identity HTTP pipeline retries by status/transport internally.',
        ],
        diagram: {
          width: 480,
          height: 205,
          nodes: [
            { id: 'base', x: 16, y: 20, w: 210, h: 42, title: 'Core::AuthenticationError', sub: 'Standalone · NO body field', tone: 'muted' },
            { id: 'u', x: 16, y: 74, w: 210, h: 36, title: 'CredentialUnavailableError', sub: 'Chain continues', tone: 'muted' },
            { id: 'f', x: 16, y: 116, w: 210, h: 36, title: 'AuthenticationFailedError', sub: 'Terminal base', tone: 'muted' },
            { id: 't', x: 16, y: 158, w: 210, h: 36, title: 'TransientAuthenticationError', sub: 'Extra public class', tone: 'rejected' },
            { id: 'c1', x: 270, y: 44, w: 194, h: 52, title: 'Redundant With Pipeline', sub: 'Pipeline retries by HTTP status', tone: 'muted' },
            { id: 'c2', x: 270, y: 118, w: 194, h: 56, title: 'Rejected: Non-Standard', sub: 'Absent in all 6 official SDKs', tone: 'rejected' },
          ],
          edges: [
            { from: 'base', to: 'c1' },
            { from: 't', to: 'c2' },
          ],
        },
      },
    ],
  },
  {
    id: 'step-3',
    step: 3,
    gateCode: 'Step 3',
    title: 'Verified Wire Contracts, MI v1 Subset & Synthetic Fixtures',
    state: 'locked',
    summary: 'LOCKED (Step 3 Done): All 8 wire contracts verified against Microsoft Learn + official SDKs; v1 MI hosts locked to IMDS (msi_res_id) + App Service/Functions/ACA (mi_res_id); Arc/Cloud Shell/SF deferred; 8 synthetic fixtures recorded under tests/fixtures/identity/.',
    sdkComparison: [
      { sdk: '.NET / Python / Go', note: 'Distinct MI adapters per host (msi_res_id on IMDS vs mi_res_id on App Service/ACA); right-to-left App Config audience derivation; K8s ..data symlink support' },
      { sdk: 'Rust', note: 'Explicit host support with strict endpoint validation and narrow v1 host set' },
    ],
    options: [
      {
        id: 'opt-a',
        verdict: 'chosen',
        label: 'Verified v1 Host Subset + 8 Upfront Wire Fixtures',
        tagline: 'IMDS + App Service/Functions/ACA in v1; Arc/Cloud Shell/SF deferred; AppConfig right-to-left audience; K8s ..data symlinks allowed',
        reasons: [
          'Verified exact parameter split: IMDS uses msi_res_id (2018-02-01, no-proxy, 404/410 retry) while App Service/Functions/ACA use mi_res_id (2019-08-01, X-IDENTITY-HEADER).',
          'Verified Workload Identity must allow symlinks on AZURE_FEDERATED_TOKEN_FILE (K8s projected volumes rotate via ..data symlinks) with 5-min cache & 64 KiB cap.',
          'Verified REST 2025-07-05+ added User-Delegation SAS for Queue (q) and Table (t) alongside Blob (b) on our pinned 2025-11-05 version.',
          '8 synthetic JSON fixtures landed under tests/fixtures/identity/ before coding Step 4.',
        ],
        diagram: {
          width: 480,
          height: 195,
          groups: [
            { x: 14, y: 14, w: 266, h: 168, title: 'Locked v1 Hosts + Fixtures', tone: 'chosen' },
            { x: 294, y: 14, w: 172, h: 168, title: 'Phase 2 / Deferred', tone: 'neutral' },
          ],
          nodes: [
            { id: 'imds', x: 28, y: 50, w: 238, h: 50, title: 'IMDS (169.254.169.254)', sub: 'Metadata:true, msi_res_id, no-proxy', tone: 'chosen' },
            { id: 'appsvc', x: 28, y: 114, w: 238, h: 50, title: 'App Service / Functions / ACA', sub: 'X-IDENTITY-HEADER, mi_res_id', tone: 'chosen' },
            { id: 'arc', x: 308, y: 50, w: 144, h: 50, title: 'Azure Arc', sub: 'Deferred post-v1', tone: 'neutral' },
            { id: 'sf', x: 308, y: 114, w: 144, h: 50, title: 'Cloud Shell / SF', sub: 'Deferred post-v1', tone: 'neutral' },
          ],
          edges: [],
        },
      },
      {
        id: 'opt-b',
        verdict: 'rejected',
        label: 'Claim Universal Managed Identity from IMDS Alone',
        tagline: 'Implement IMDS only and advertise full Managed Identity parity',
        reasons: [
          'Rejected: fails immediately on Azure App Service, Functions, Container Apps, and Azure Arc.',
          'Discovering protocol quirks during implementation creates churn across transport, retry, and client code.',
        ],
        diagram: {
          width: 480,
          height: 165,
          nodes: [
            { id: 'imds', x: 24, y: 52, w: 170, h: 60, title: 'IMDS Only', sub: '169.254.169.254', tone: 'muted' },
            { id: 'fail', x: 244, y: 52, w: 210, h: 60, title: 'App Service / ACA / Arc', sub: 'Broken at runtime', tone: 'rejected' },
          ],
          edges: [
            { from: 'imds', to: 'fail', label: 'missing protocols', crossed: true },
          ],
        },
      },
    ],
  },
  {
    id: 'step-4',
    step: 4,
    gateCode: 'Step 4',
    title: 'Isolate Core Prerequisite Security & Header Fixes',
    state: 'locked',
    summary: 'DONE (6/6 Complete): All 6 Core/client prerequisite fixes landed and verified (StaticToken TLS, AppConfig::Uri scheme/TLS, Transport max_redirect=0 + no_proxy, Storage::DateHeader x-ms-date, strict ClientOptions->credential rejection, standalone Core::AuthenticationError + Retry.pm terminal guard). Step 6 is now unblocked.',
    sdkComparison: [
      { sdk: '.NET / Python / Go / Rust', note: 'Disable auth-forwarding on redirects, bypass proxy for IMDS, and send x-ms-date on every Storage Bearer request' },
    ],
    options: [
      {
        id: 'opt-a',
        verdict: 'chosen',
        label: 'Dedicated Prerequisite Fix Slice First',
        tagline: 'Land & regression-test all 6 Core fixes before writing any Identity code',
        reasons: [
          'Clean, auditable security fixes with isolated regression tests.',
          'Prevents silent live-Azure failures (Storage rejects Bearer requests missing x-ms-date).',
          'Closes bearer-token redirect leak and IMDS corporate-proxy failures before Step 6.',
        ],
        diagram: {
          width: 480,
          height: 200,
          nodes: [
            { id: 'f1', x: 14, y: 18, w: 144, h: 48, title: 'StaticToken + AppCfg', sub: 'Enforce remote HTTPS', tone: 'chosen' },
            { id: 'f2', x: 168, y: 18, w: 144, h: 48, title: 'Transport::Default', sub: 'max_redirect=0, no-proxy', tone: 'chosen' },
            { id: 'f3', x: 322, y: 18, w: 144, h: 48, title: 'Storage x-ms-date', sub: 'Per-try UTC date policy', tone: 'chosen' },
            { id: 'f4', x: 64, y: 92, w: 166, h: 48, title: 'ClientOptions Conflict', sub: 'Fail fast, no silent drop', tone: 'chosen' },
            { id: 'f5', x: 250, y: 92, w: 166, h: 48, title: 'RFC 6749 Error Boundary', sub: 'Redacted, separate retry', tone: 'chosen' },
            { id: 'ok', x: 140, y: 154, w: 200, h: 34, title: 'Unblocks Step 6 & Step 8', sub: '', tone: 'accent' },
          ],
          edges: [],
        },
      },
      {
        id: 'opt-b',
        verdict: 'rejected',
        label: 'Patch Core Inline While Building DefaultCredential',
        tagline: 'Mix security bug fixes into large Identity feature PRs',
        reasons: [
          'Rejected: obscures security regressions inside feature diffs and risks shipping incomplete TLS/redirect coverage.',
        ],
        diagram: {
          width: 480,
          height: 150,
          nodes: [
            { id: 'mix', x: 90, y: 42, w: 300, h: 66, title: 'Mixed Security Fixes + New Identity', sub: 'Hard to audit, easy to miss regressions', tone: 'rejected' },
          ],
          edges: [],
        },
      },
    ],
  },
  {
    id: 'step-5',
    step: 5,
    gateCode: 'Step 5',
    title: 'Shared Key Remote-HTTP Enforcement vs Aspire Emulators',
    state: 'locked',
    summary: 'DONE (6/6 Complete): Blob, Queue, and Table Shared Key parsers enforce HTTPS outside loopback by default and support non-loopback HTTP emulators via explicit endpoint-bound allow_http_endpoint; verified by offline suite (36 files, 340 tests) and Aspire Azurite suites including dedicated test-emulator-*-http-opt-in wire tests (Blobs 25/25, Queues 22/22, Tables 22/22).',
    sdkComparison: [
      { sdk: '.NET / Python / JS', note: 'Allow explicit emulator endpoints (UseDevelopmentStorage / custom URI) while defaulting production Storage to HTTPS' },
    ],
    options: [
      {
        id: 'opt-a',
        verdict: 'chosen',
        label: 'HTTPS Default + Explicit Endpoint-Bound Emulator Opt-In',
        tagline: 'Reject remote HTTP by default; allow loopback + explicitly opted-in Aspire host',
        reasons: [
          'Satisfies Security Baseline for all remote production Storage accounts.',
          'Keeps Aspire container-networked Azurite hostnames (non-loopback) working cleanly.',
          'Independent of Entra — does not block Steps 6–8.',
        ],
        diagram: {
          width: 480,
          height: 195,
          nodes: [
            { id: 'in', x: 14, y: 68, w: 120, h: 56, title: 'Shared Key URI', sub: 'Blob/Queue/Table', tone: 'neutral' },
            { id: 'https', x: 176, y: 16, w: 130, h: 46, title: 'https:// remote', sub: 'Allowed', tone: 'chosen' },
            { id: 'emu', x: 176, y: 74, w: 130, h: 46, title: 'Loopback / Opt-in', sub: 'Aspire Azurite OK', tone: 'chosen' },
            { id: 'http', x: 176, y: 132, w: 130, h: 46, title: 'Unopted http://', sub: 'Rejected!', tone: 'rejected' },
            { id: 'res', x: 344, y: 50, w: 122, h: 52, title: 'Safe Default', sub: 'Zero Aspire break', tone: 'accent' },
          ],
          edges: [
            { from: 'in', to: 'https' },
            { from: 'in', to: 'emu' },
            { from: 'in', to: 'http', crossed: true },
            { from: 'https', to: 'res' },
            { from: 'emu', to: 'res' },
          ],
        },
      },
      {
        id: 'opt-b',
        verdict: 'rejected',
        label: 'Strict Loopback-Only OR Leave Remote HTTP Open',
        tagline: 'Either reject every non-127.0.0.1 HTTP host or never enforce HTTPS',
        reasons: [
          'Strict loopback-only breaks Docker/Aspire container hostnames (e.g. http://azurite:10000).',
          'Leaving remote HTTP open violates the Security Baseline.',
        ],
        diagram: {
          width: 480,
          height: 165,
          nodes: [
            { id: 'a', x: 24, y: 48, w: 200, h: 66, title: 'Loopback-Only Check', sub: 'Breaks Aspire container hosts', tone: 'rejected' },
            { id: 'b', x: 256, y: 48, w: 200, h: 66, title: 'Allow Remote HTTP', sub: 'Violates Security Baseline', tone: 'rejected' },
          ],
          edges: [],
        },
      },
    ],
  },
  {
    id: 'step-6',
    step: 6,
    gateCode: 'Step 6',
    title: 'Continuous Access Evaluation (401 CAE Claims Challenge)',
    state: 'locked',
    summary: 'DONE (6/6 Complete): Core AccessToken/TokenRequestContext/TokenCredential, BearerToken policy (HTTPS + CAE 401 single-retry + multi-tenant), fork-safe TokenCache, OAuthClient, and ClientSecret/WorkloadIdentity/Environment credentials implemented and verified (30 files, 260 tests). Steps 7 & 8 unblocked.',
    sdkComparison: [
      { sdk: '.NET', note: 'BearerTokenAuthenticationPolicy handles 401 WWW-Authenticate claims challenges with single retry' },
      { sdk: 'Python', note: 'BearerTokenCredentialPolicy.on_challenge parses WWW-Authenticate claims & retries once' },
      { sdk: 'Go / Java / JS', note: 'Built-in CAE claims challenge handler in Core bearer policy' },
    ],
    options: [
      {
        id: 'opt-a',
        verdict: 'chosen',
        label: 'Bounded Single-Retry CAE Claims Handler',
        tagline: 'Decode base64 claims from 401 WWW-Authenticate, bypass cache, retry once',
        reasons: [
          'Enterprise Entra tenants with Conditional Access / CAE return 401 insufficient_claims even for unexpired tokens.',
          'Single-retry loop guard prevents infinite 401 storms.',
          'Refuses non-HTTPS remote URLs before calling get_token().',
        ],
        diagram: {
          width: 480,
          height: 200,
          nodes: [
            { id: 'req', x: 14, y: 26, w: 118, h: 50, title: 'Bearer Request', sub: 'Cached JWT', tone: 'accent' },
            { id: 'svc', x: 178, y: 26, w: 132, h: 50, title: 'Azure Service', sub: '401 + claims', tone: 'warn' },
            { id: 'parse', x: 344, y: 26, w: 122, h: 50, title: 'Parse Challenge', sub: 'Base64 JSON', tone: 'chosen' },
            { id: 'tok', x: 344, y: 124, w: 122, h: 52, title: 'get_token(claims)', sub: 'Bypass cache', tone: 'chosen' },
            { id: 'retry', x: 140, y: 124, w: 158, h: 52, title: 'Single Retry (max 1)', sub: 'Loop guard stops 2nd 401', tone: 'chosen' },
          ],
          edges: [
            { from: 'req', to: 'svc', label: '1st try' },
            { from: 'svc', to: 'parse', label: '401' },
            { from: 'parse', to: 'tok', label: 'step-up' },
            { from: 'tok', to: 'retry', label: 'fresh JWT' },
          ],
        },
      },
      {
        id: 'opt-b',
        verdict: 'rejected',
        label: 'Ignore WWW-Authenticate & Fail Every 401',
        tagline: 'Treat all 401 responses as terminal authentication errors',
        reasons: [
          'Rejected: breaks real enterprise Entra tenants with Continuous Access Evaluation enabled.',
        ],
        diagram: {
          width: 480,
          height: 155,
          nodes: [
            { id: 'a', x: 24, y: 46, w: 185, h: 60, title: '401 insufficient_claims', sub: 'Valid CAE challenge', tone: 'warn' },
            { id: 'b', x: 268, y: 46, w: 185, h: 60, title: 'Hard Failure', sub: 'Enterprise tenants broken', tone: 'rejected' },
          ],
          edges: [
            { from: 'a', to: 'b', label: 'ignored', crossed: true },
          ],
        },
      },
    ],
  },
  {
    id: 'step-7',
    step: 7,
    gateCode: 'Step 7',
    title: 'DefaultCredential Chain & Windows CLI Subprocess Safety',
    state: 'planned',
    summary: 'Deterministic 5-provider chain (Env -> Workload -> Managed -> az -> azd) with hosted fail-fast and explicit Win32 .cmd safe execution + timeout.',
    sdkComparison: [
      { sdk: '.NET / Python', note: 'DefaultAzureCredential fails fast on broken configured hosted creds, continues across absent dev tools; handles Windows az.cmd safely' },
      { sdk: 'Rust', note: 'Narrower DeveloperToolsCredential + hosted credentials without IDE sprawl' },
    ],
    options: [
      {
        id: 'opt-a',
        verdict: 'chosen',
        label: '5-Step Chain + Hosted Fail-Fast + Win32 Safe Runner',
        tagline: 'No shell interpolation, bounded timeout/output, expires_on epoch parsing',
        reasons: [
          'Prevents silent identity confusion when a configured hosted credential fails.',
          'Handles Windows az.cmd without cmd.exe metacharacter injection or hung pipes.',
          'Omits IDE/interactive browser sprawl in v1 (following Rust pragmatism).',
        ],
        diagram: {
          width: 480,
          height: 205,
          nodes: [
            { id: 'h1', x: 14, y: 20, w: 96, h: 52, title: '1. Env', sub: 'Fail-fast', tone: 'chosen' },
            { id: 'h2', x: 120, y: 20, w: 100, h: 52, title: '2. Workload', sub: 'Fail-fast', tone: 'chosen' },
            { id: 'h3', x: 230, y: 20, w: 104, h: 52, title: '3. Managed', sub: 'Fail-fast', tone: 'chosen' },
            { id: 'd1', x: 344, y: 20, w: 122, h: 52, title: '4-5. az / azd', sub: 'Dev continue', tone: 'accent' },
            { id: 'win', x: 64, y: 118, w: 352, h: 62, title: 'Safe Subprocess Contract (POSIX + MSWin32)', sub: 'No shell interpolation | .cmd arg safety | timeout + byte cap | epoch parse', tone: 'chosen' },
          ],
          edges: [
            { from: 'h1', to: 'h2' },
            { from: 'h2', to: 'h3' },
            { from: 'h3', to: 'd1' },
          ],
        },
      },
      {
        id: 'opt-b',
        verdict: 'rejected',
        label: "Naive open '-|', 'az' + alarm OR Always Continue",
        tagline: 'POSIX-only pipe execution or silent fallback on every failure',
        reasons: [
          'Rejected (naive open + alarm): breaks on Windows az.cmd, risks cmd.exe metacharacter injection, and hangs on uninterruptible pipes.',
          'Rejected (always continue): a broken Managed Identity could silently fall back to another identity.',
        ],
        diagram: {
          width: 480,
          height: 165,
          nodes: [
            { id: 'a', x: 20, y: 46, w: 208, h: 66, title: "Naive open '-|' + alarm", sub: 'Win32 az.cmd injection / hang', tone: 'rejected' },
            { id: 'b', x: 252, y: 46, w: 208, h: 66, title: 'Swallow Hosted Failures', sub: 'Silent identity confusion', tone: 'rejected' },
          ],
          edges: [],
        },
      },
    ],
  },
  {
    id: 'step-8',
    step: 8,
    gateCode: 'Step 8',
    title: 'Decouple Entra Client Retrofit From SAS Issuance',
    state: 'planned',
    summary: 'Retrofit Blob, Queue, Table, and App Configuration for Entra immediately after Steps 4 & 6 without waiting for Step 9 SAS builders.',
    sdkComparison: [
      { sdk: '.NET / Python / Go / Rust', note: 'Data-plane Entra auth ships independently of SAS builder helpers; only User-Delegation SAS requires both' },
    ],
    options: [
      {
        id: 'opt-a',
        verdict: 'chosen',
        label: 'Decoupled Parallel Tracks (Entra vs SAS)',
        tagline: 'Step 8 ships Entra to all 4 clients immediately; joins Step 9 only for UDSAS',
        reasons: [
          'Entra retrofit has zero technical dependency on Account/Service SAS builders.',
          'Unblocks key-disabled / RBAC-only live Azure accounts sooner (including Aspire provisioning).',
          'Only User-Delegation SAS (second half of Step 9) needs both Entra and SAS builders.',
        ],
        diagram: {
          width: 480,
          height: 190,
          nodes: [
            { id: 's6', x: 16, y: 30, w: 120, h: 50, title: 'Steps 4 + 6', sub: 'Core + Bearer', tone: 'chosen' },
            { id: 's8', x: 176, y: 30, w: 132, h: 50, title: 'Step 8 Retrofit', sub: '4 Clients Entra', tone: 'chosen' },
            { id: 's9a', x: 16, y: 118, w: 158, h: 50, title: 'Step 9a: Acct/Svc SAS', sub: 'Unblocked since Step 1', tone: 'accent' },
            { id: 's9b', x: 336, y: 74, w: 130, h: 54, title: 'Step 9b: UDSAS', sub: 'Joins 6 + 8', tone: 'accent' },
          ],
          edges: [
            { from: 's6', to: 's8' },
            { from: 's8', to: 's9b', dashed: true },
            { from: 's9a', to: 's9b' },
          ],
        },
      },
      {
        id: 'opt-b',
        verdict: 'rejected',
        label: 'Block Entra Retrofit on SAS Issuance & Step 5',
        tagline: 'Serialize all auth work behind SAS builders and Shared Key HTTP hardening',
        reasons: [
          'Rejected: artificially delays Entra adoption across Blob, Queue, Table, and App Configuration.',
        ],
        diagram: {
          width: 480,
          height: 150,
          nodes: [
            { id: 'a', x: 20, y: 46, w: 124, h: 56, title: 'Step 5 HTTP', sub: 'Unrelated', tone: 'muted' },
            { id: 'b', x: 176, y: 46, w: 124, h: 56, title: 'Step 9 SAS', sub: 'Unrelated', tone: 'muted' },
            { id: 'c', x: 332, y: 46, w: 128, h: 56, title: 'Step 8 Entra', sub: 'Delayed!', tone: 'rejected' },
          ],
          edges: [
            { from: 'a', to: 'b', crossed: true },
            { from: 'b', to: 'c', crossed: true },
          ],
        },
      },
    ],
  },
  {
    id: 'step-9',
    step: 9,
    gateCode: 'Step 9',
    title: 'Typed Per-Service Storage SAS Builders & UDSAS Scope',
    state: 'planned',
    summary: 'Provide typed Account SAS and per-service Blob/Queue/Table Service SAS builders returning SecretString-wrapped tokens; User-Delegation SAS for Blob (b), Queue (q), and Table (t) on pinned REST 2025-11-05 (>= 2025-07-05).',
    sdkComparison: [
      { sdk: '.NET', note: 'AccountSasBuilder, BlobSasBuilder, QueueSasBuilder, TableSasBuilder + User-Delegation SAS on 2025-07-05+' },
      { sdk: 'Python', note: 'generate_account_sas, generate_blob_sas, generate_queue_sas, generate_table_sas' },
      { sdk: 'Go / JS / Java', note: 'Typed service-specific permission/signature builders matching Azure REST versions' },
    ],
    options: [
      {
        id: 'opt-a',
        verdict: 'chosen',
        label: 'Typed Per-Service Builders + SecretString Output',
        tagline: 'Validate permissions, canonical order, time bounds, and REST support before signing',
        reasons: [
          'Catches invalid permission/service combinations before signing rather than emitting broken tokens.',
          'Cross-checked against reference SDK (.NET/Python/JS) deterministic test vectors.',
          'Step 3 verified REST 2025-07-05 added identical POST /?restype=service&comp=userdelegationkey for Queue (q) and Table (t) alongside Blob (b) on our pinned 2025-11-05 version.',
        ],
        diagram: {
          width: 480,
          height: 200,
          nodes: [
            { id: 'acct', x: 14, y: 20, w: 140, h: 48, title: 'AccountSasBuilder', sub: 'Services + types', tone: 'chosen' },
            { id: 'svc', x: 14, y: 80, w: 140, h: 48, title: 'Blob/Queue/Table', sub: 'Service SAS builders', tone: 'chosen' },
            { id: 'ud', x: 14, y: 140, w: 140, h: 48, title: 'User-Delegation SAS', sub: 'Blob(b), Queue(q), Table(t)', tone: 'accent' },
            { id: 'val', x: 190, y: 74, w: 120, h: 58, title: 'Canonicalizer', sub: 'SDK test vectors', tone: 'chosen' },
            { id: 'out', x: 342, y: 74, w: 124, h: 58, title: 'SecretString', sub: 'Redacted SAS URI', tone: 'chosen' },
          ],
          edges: [
            { from: 'acct', to: 'val' },
            { from: 'svc', to: 'val' },
            { from: 'ud', to: 'val' },
            { from: 'val', to: 'out' },
          ],
        },
      },
      {
        id: 'opt-b',
        verdict: 'rejected',
        label: 'Single Generic Unvalidated Hash SAS Signer',
        tagline: 'Accept free-form hash parameters across all Storage services',
        reasons: [
          'Rejected: silently shifts signature meaning across REST versions and makes invalid permission orders easy to emit.',
        ],
        diagram: {
          width: 480,
          height: 150,
          nodes: [
            { id: 'h', x: 24, y: 46, w: 190, h: 58, title: 'sign_sas(%freeform)', sub: 'No schema validation', tone: 'rejected' },
            { id: 'bad', x: 266, y: 46, w: 190, h: 58, title: 'Silent 403 / Bad Sig', sub: 'REST version drift', tone: 'rejected' },
          ],
          edges: [
            { from: 'h', to: 'bad', crossed: true },
          ],
        },
      },
    ],
  },
  {
    id: 'step-10',
    step: 10,
    gateCode: 'Step 10',
    title: 'Offline Mocks + Live Azure RBAC Gates vs Emulator-Only Proof',
    state: 'in-progress',
    summary: 'Gate every advertised (service, auth) pair on offline deterministic mocks PLUS real live-Azure RBAC validation; keep Azurite --oauth basic as non-RBAC smoke only.',
    sdkComparison: [
      { sdk: '.NET / Python / Go / Rust', note: 'Record/playback + live Azure integration pipelines; never claim Entra RBAC proof from Azurite alone' },
    ],
    options: [
      {
        id: 'opt-a',
        verdict: 'chosen',
        label: 'Mock Entra/IMDS + Live Azure RBAC Gates + Teardown',
        tagline: 'Deterministic offline tests + real live RBAC/audience/403/401/redaction proofs',
        reasons: [
          'Proves real Entra JWT validation, RBAC propagation, Storage x-ms-date, and App Config WWW-Authenticate.',
          'Shared Key & precomputed SAS live gates already confirmed (2026-11-06); Entra & issued SAS follow the same bar.',
          'Every live campaign ends with verified resource deletion and credential purge.',
        ],
        diagram: {
          width: 480,
          height: 195,
          nodes: [
            { id: 'm', x: 14, y: 24, w: 142, h: 52, title: 'Offline Mock Server', sub: 'Entra/IMDS/CAE/fork', tone: 'chosen' },
            { id: 'az', x: 14, y: 112, w: 142, h: 52, title: 'Azurite --oauth basic', sub: 'Smoke wiring only', tone: 'neutral' },
            { id: 'live', x: 192, y: 66, w: 136, h: 60, title: 'Live Azure RBAC', sub: '200 / 403 / 401\nKey-disabled acct', tone: 'chosen' },
            { id: 'td', x: 358, y: 66, w: 108, h: 60, title: 'Teardown', sub: 'Delete RG +\npurge creds', tone: 'accent' },
          ],
          edges: [
            { from: 'm', to: 'live', label: 'unit gate' },
            { from: 'az', to: 'live', label: 'smoke', dashed: true },
            { from: 'live', to: 'td', label: 'always' },
          ],
        },
      },
      {
        id: 'opt-b',
        verdict: 'rejected',
        label: 'Rely on Azurite / App Config Emulator for Entra Proof',
        tagline: 'Skip live Azure RBAC gates and claim Entra support from emulator runs',
        reasons: [
          'Rejected: Azurite --oauth basic skips Entra signatures & RBAC; App Config emulator performs no auth at all.',
          'Would ship broken audience/RBAC/x-ms-date/WWW-Authenticate behavior to real Azure users.',
        ],
        diagram: {
          width: 480,
          height: 155,
          nodes: [
            { id: 'e1', x: 24, y: 46, w: 190, h: 60, title: 'Azurite / AppCfg Emu', sub: 'No Entra sig or RBAC', tone: 'rejected' },
            { id: 'e2', x: 266, y: 46, w: 190, h: 60, title: 'False Confidence', sub: 'Fails on live Azure', tone: 'rejected' },
          ],
          edges: [
            { from: 'e1', to: 'e2', label: 'untested RBAC', crossed: true },
          ],
        },
      },
    ],
  },
];

export function getDecisionById(id) {
  return DECISIONS.find((d) => d.id === id) || null;
}

export function getDecisionsForStep(stepNum) {
  return DECISIONS.filter((d) => d.step === stepNum);
}
