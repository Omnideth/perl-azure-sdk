using Microsoft.Extensions.Logging;

namespace PerlAzureSdk.AspireTesting;

internal sealed class BoundedLogCollector : ILoggerProvider
{
    private const int MaximumCollectedCharacters = 1024 * 1024;
    private readonly Queue<LogEntry> _entries = new();
    private readonly object _sync = new();
    private int _collectedCharacters;
    private long _sequence;

    /// <summary>
    /// Creates a logger that records sanitized output for one category.
    /// </summary>
    public ILogger CreateLogger(string categoryName)
    {
        return new CollectorLogger(this, categoryName);
    }

    /// <summary>
    /// Releases collector resources.
    /// </summary>
    public void Dispose()
    {
    }

    /// <summary>
    /// Returns the sequence assigned to the next log entry.
    /// </summary>
    public long GetPosition()
    {
        lock (_sync)
        {
            return _sequence;
        }
    }

    /// <summary>
    /// Returns bounded output written after a position and accepted by a category predicate.
    /// </summary>
    public string GetOutput(
        long position,
        Func<string, bool> categoryPredicate,
        int maximumCharacters)
    {
        lock (_sync)
        {
            var output = new System.Text.StringBuilder();
            foreach (var entry in _entries)
            {
                if (entry.Sequence < position || !categoryPredicate(entry.Category))
                {
                    continue;
                }

                AppendBounded(output, entry.Message, maximumCharacters);
                if (output.Length >= maximumCharacters)
                {
                    break;
                }
            }

            return output.ToString().TrimEnd();
        }
    }

    private static void AppendBounded(
        System.Text.StringBuilder output,
        string line,
        int maximumCharacters)
    {
        const string truncationMarker = "...[truncated]";
        var separatorLength = output.Length > 0 ? Environment.NewLine.Length : 0;
        var available = maximumCharacters - output.Length - separatorLength;
        if (available <= 0)
        {
            return;
        }

        if (output.Length > 0)
        {
            output.AppendLine();
        }

        if (line.Length <= available)
        {
            output.Append(line);
            return;
        }

        var prefixLength = Math.Max(0, available - truncationMarker.Length);
        output.Append(line.AsSpan(0, prefixLength));
        output.Append(truncationMarker.AsSpan(0, Math.Min(truncationMarker.Length, available - prefixLength)));
    }

    private void Record(string category, LogLevel level, string message)
    {
        var sanitized = ResourceLogSanitizer.Sanitize($"[{level}] {category}: {message}");

        lock (_sync)
        {
            while (_entries.Count > 0
                && _collectedCharacters + sanitized.Length > MaximumCollectedCharacters)
            {
                _collectedCharacters -= _entries.Dequeue().Message.Length;
            }

            var entry = new LogEntry(_sequence++, category, sanitized);
            _entries.Enqueue(entry);
            _collectedCharacters += sanitized.Length;
        }
    }

    private sealed class CollectorLogger(BoundedLogCollector collector, string category) : ILogger
    {
        /// <summary>
        /// Creates a no-op logging scope.
        /// </summary>
        public IDisposable? BeginScope<TState>(TState state)
            where TState : notnull
        {
            return null;
        }

        /// <summary>
        /// Captures all enabled log levels.
        /// </summary>
        public bool IsEnabled(LogLevel logLevel)
        {
            return logLevel != LogLevel.None;
        }

        /// <summary>
        /// Formats and records one sanitized log message.
        /// </summary>
        public void Log<TState>(
            LogLevel logLevel,
            EventId eventId,
            TState state,
            Exception? exception,
            Func<TState, Exception?, string> formatter)
        {
            ArgumentNullException.ThrowIfNull(formatter);
            if (!IsEnabled(logLevel))
            {
                return;
            }

            var message = formatter(state, exception);
            if (exception is not null)
            {
                message = $"{message}{Environment.NewLine}{exception.Message}";
            }

            collector.Record(category, logLevel, message);
        }
    }

    private sealed record LogEntry(long Sequence, string Category, string Message);
}