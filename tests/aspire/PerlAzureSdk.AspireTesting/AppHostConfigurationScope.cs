using Aspire.Hosting;

namespace PerlAzureSdk.AspireTesting;

/// <summary>
/// Owns an unstarted Aspire builder for configuration tests and disposes its host resources on teardown.
/// </summary>
public sealed class AppHostConfigurationScope : IAsyncDisposable
{
    private DistributedApplication? _application;

    /// <summary>
    /// Gets the configured Aspire application builder under test.
    /// </summary>
    public IDistributedApplicationBuilder Builder { get; }

    /// <summary>
    /// Initializes a disposal scope around an Aspire builder without starting the host.
    /// </summary>
    /// <param name="builder">Configured Aspire application builder.</param>
    public AppHostConfigurationScope(IDistributedApplicationBuilder builder)
    {
        ArgumentNullException.ThrowIfNull(builder);
        Builder = builder;
    }

    /// <summary>
    /// Builds the Aspire application once without starting DCP or any hosted services.
    /// </summary>
    /// <returns>The built, unstarted <see cref="DistributedApplication"/>.</returns>
    public DistributedApplication Build()
    {
        _application ??= Builder.Build();

        return _application;
    }

    /// <summary>
    /// Ensures the underlying host is built and disposed so configuration file watchers are released.
    /// </summary>
    public async ValueTask DisposeAsync()
    {
        if (_application is null)
        {
            try
            {
                _application = Builder.Build();
            }
            catch
            {
                return;
            }
        }

        await _application.DisposeAsync().ConfigureAwait(false);
    }
}
