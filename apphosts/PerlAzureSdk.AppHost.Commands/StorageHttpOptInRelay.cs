using System.Net;
using System.Net.Sockets;
using Microsoft.Extensions.Hosting;

namespace PerlAzureSdk.AppHost.Commands;

/// <summary>
/// Exposes a local Azurite endpoint on a non-loopback-allowlisted authority for HTTP opt-in tests.
/// </summary>
internal sealed class StorageHttpOptInRelay : IAsyncDisposable
{
    private const string RelayBindAddress = "127.0.0.2";
    private const string FallbackNonLoopbackHost = "azurite.localhost";

    private readonly SemaphoreSlim _gate = new(1, 1);
    private readonly CancellationTokenSource _shutdownCts = new();
    private TcpListener? _listener;
    private Task? _acceptLoop;
    private string? _targetHost;
    private int _targetPort;
    private string? _exposedHost;
    private int _exposedPort;
    private int _disposed;

    /// <summary>
    /// Returns a host and port that reaches Azurite while bypassing the SDK's loopback allowlist.
    /// </summary>
    internal async Task<(string Host, int Port)> GetNonLoopbackAuthorityAsync(
        string targetHost,
        int targetPort,
        CancellationToken cancellationToken)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(targetHost);
        ArgumentOutOfRangeException.ThrowIfLessThanOrEqual(targetPort, 0);

        ObjectDisposedException.ThrowIf(Volatile.Read(ref _disposed) != 0, this);

        await _gate.WaitAsync(cancellationToken);
        try
        {
            ObjectDisposedException.ThrowIf(Volatile.Read(ref _disposed) != 0, this);

            if (_exposedHost is not null
                && string.Equals(_targetHost, targetHost, StringComparison.OrdinalIgnoreCase)
                && _targetPort == targetPort)
            {
                return (_exposedHost, _exposedPort);
            }

            await StopListenerCoreAsync();

            // Prefer a local-only 127.0.0.2 TCP relay so host-run Perl scripts reach Azurite on
            // Windows and Linux without exposing Azurite on LAN interfaces or relying on DNS.
            if (TryStartLocalRelay(targetHost, targetPort, out var relayPort))
            {
                _targetHost = targetHost;
                _targetPort = targetPort;
                _exposedHost = RelayBindAddress;
                _exposedPort = relayPort;

                return (_exposedHost, _exposedPort);
            }

            // macOS may not configure 127.0.0.2 on lo0 by default, but resolves *.localhost per RFC 6761.
            if (await CanConnectDirectlyAsync(FallbackNonLoopbackHost, targetPort, cancellationToken))
            {
                _targetHost = targetHost;
                _targetPort = targetPort;
                _exposedHost = FallbackNonLoopbackHost;
                _exposedPort = targetPort;

                return (_exposedHost, _exposedPort);
            }

            throw new InvalidOperationException(
                $"Unable to bind local relay on {RelayBindAddress} or connect directly to "
                + $"{FallbackNonLoopbackHost}:{targetPort} for Azurite HTTP opt-in round-trip testing.");
        }
        finally
        {
            _gate.Release();
        }
    }

    private bool TryStartLocalRelay(string targetHost, int targetPort, out int relayPort)
    {
        TcpListener? listener = null;
        try
        {
            listener = new TcpListener(IPAddress.Parse(RelayBindAddress), 0);
            listener.Start();
            relayPort = ((IPEndPoint)listener.LocalEndpoint).Port;
            _listener = listener;
            _acceptLoop = RunAcceptLoopAsync(listener, targetHost, targetPort, _shutdownCts.Token);

            return true;
        }
        catch (SocketException)
        {
            listener?.Stop();
            relayPort = 0;

            return false;
        }
    }

    private static async Task<bool> CanConnectDirectlyAsync(
        string host,
        int port,
        CancellationToken cancellationToken)
    {
        using var probeTimeout = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        probeTimeout.CancelAfter(TimeSpan.FromSeconds(1));

        try
        {
            using var client = new TcpClient();
            await client.ConnectAsync(host, port, probeTimeout.Token);

            return true;
        }
        catch (Exception ex) when (ex is SocketException or OperationCanceledException)
        {
            return false;
        }
    }

    private static async Task RunAcceptLoopAsync(
        TcpListener listener,
        string targetHost,
        int targetPort,
        CancellationToken cancellationToken)
    {
        try
        {
            while (!cancellationToken.IsCancellationRequested)
            {
                var client = await listener.AcceptTcpClientAsync(cancellationToken);
                _ = ForwardConnectionAsync(client, targetHost, targetPort, cancellationToken);
            }
        }
        catch (OperationCanceledException)
        {
        }
        catch (ObjectDisposedException)
        {
        }
        catch (SocketException)
        {
        }
    }

    private static async Task ForwardConnectionAsync(
        TcpClient client,
        string targetHost,
        int targetPort,
        CancellationToken cancellationToken)
    {
        using (client)
        using (var upstream = new TcpClient())
        {
            try
            {
                client.NoDelay = true;
                upstream.NoDelay = true;

                await upstream.ConnectAsync(targetHost, targetPort, cancellationToken);

                await using var clientStream = client.GetStream();
                await using var upstreamStream = upstream.GetStream();

                var clientToUpstream = CopyAndHalfCloseAsync(clientStream, upstreamStream, upstream, cancellationToken);
                var upstreamToClient = CopyAndHalfCloseAsync(upstreamStream, clientStream, client, cancellationToken);

                await Task.WhenAll(clientToUpstream, upstreamToClient);
            }
            catch (Exception ex) when (ex is IOException or SocketException or ObjectDisposedException or OperationCanceledException)
            {
            }
        }
    }

    private static async Task CopyAndHalfCloseAsync(
        NetworkStream source,
        NetworkStream destination,
        TcpClient destinationClient,
        CancellationToken cancellationToken)
    {
        try
        {
            await source.CopyToAsync(destination, cancellationToken);
            destinationClient.Client.Shutdown(SocketShutdown.Send);
        }
        catch (Exception ex) when (ex is IOException or SocketException or ObjectDisposedException or OperationCanceledException)
        {
        }
    }

    private async Task StopListenerCoreAsync()
    {
        if (_listener is not null)
        {
            _listener.Stop();
            _listener = null;
        }

        if (_acceptLoop is not null)
        {
            try
            {
                await _acceptLoop;
            }
            catch (OperationCanceledException)
            {
            }

            _acceptLoop = null;
        }
    }

    /// <inheritdoc />
    public async ValueTask DisposeAsync()
    {
        if (Interlocked.Exchange(ref _disposed, 1) != 0)
        {
            return;
        }

        await _gate.WaitAsync();
        try
        {
            await _shutdownCts.CancelAsync();
            await StopListenerCoreAsync();
            _shutdownCts.Dispose();
        }
        finally
        {
            _gate.Release();
            _gate.Dispose();
        }
    }
}

/// <summary>
/// Ties <see cref="StorageHttpOptInRelay"/> teardown to the Aspire host shutdown lifecycle.
/// </summary>
internal sealed class StorageHttpOptInRelayLifecycleService(StorageHttpOptInRelay relay) : IHostedService
{
    public Task StartAsync(CancellationToken cancellationToken)
    {
        return Task.CompletedTask;
    }

    public async Task StopAsync(CancellationToken cancellationToken)
    {
        await relay.DisposeAsync();
    }
}
