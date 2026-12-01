using System.ComponentModel;
using System.Diagnostics;
using System.Text;
using Aspire.Hosting;
using Aspire.Hosting.ApplicationModel;
using Aspire.Hosting.Azure;

namespace PerlAzureSdk.AppHost.Commands;

/// <summary>
/// Adds the repository-confined Blob upload command to an Aspire Blob resource.
/// </summary>
public static class BlobUploadCommand
{
	/// <summary>
	/// Adds an upload command that accepts files only from the repository data directory.
	/// </summary>
	/// <param name="blobs">Blob resource that supplies the child-only connection string.</param>
	/// <param name="appHostDirectory">Absolute AppHost directory.</param>
	/// <returns>The Blob resource builder for further configuration.</returns>
	public static IResourceBuilder<AzureBlobStorageResource> WithUploadFileCommand(
		this IResourceBuilder<AzureBlobStorageResource> blobs,
		string appHostDirectory)
	{
		ArgumentNullException.ThrowIfNull(blobs);
		ArgumentException.ThrowIfNullOrWhiteSpace(appHostDirectory);

		return blobs.WithCommand(
			name: "upload-file",
			displayName: "Upload file",
			executeCommand: async context =>
			{
				var requestedFile = context.Arguments.GetString("file");
				var requestedContainer = context.Arguments.GetString("container");
				if (!TryResolveDataFile(appHostDirectory, requestedFile, out var dataRoot, out var error))
				{
					return CommandResults.Failure(error);
				}

				string? connectionString;
				try
				{
					connectionString = await blobs.Resource.ConnectionStringExpression
						.GetValueAsync(context.CancellationToken);
				}
				catch (OperationCanceledException)
				{
					return CommandResults.Canceled();
				}

				if (string.IsNullOrEmpty(connectionString))
				{
					return CommandResults.Failure("Blob storage is not ready.");
				}

				return await RunBlobUploaderAsync(
					appHostDirectory,
					dataRoot,
					requestedFile!,
					requestedContainer,
					connectionString,
					context.CancellationToken);
			},
			commandOptions: CreateOptions(appHostDirectory));
	}

	// Keep command metadata and validation beside the handler that consumes it.
	private static CommandOptions CreateOptions(string appHostDirectory)
	{
		return new CommandOptions
		{
			Description = "Upload one file from the repository data directory.",
			IconName = "ArrowUpload",
			Arguments =
			[
				new InteractionInput
				{
					Name = "file",
					Label = "File",
					Description = "Path relative to the repository data directory.",
					InputType = InputType.Text,
					Required = true,
					MaxLength = 1024,
				},
				new InteractionInput
				{
					Name = "container",
					Label = "Container",
					Description = "Optional target container; defaults to phase3-files.",
					InputType = InputType.Text,
					Required = false,
					MaxLength = 63,
				},
			],
			ValidateArguments = context =>
			{
				var requestedFile = context.Inputs.GetString("file");
				if (!TryResolveDataFile(appHostDirectory, requestedFile, out _, out var error))
				{
					context.AddValidationError("file", error);
				}

				return Task.CompletedTask;
			},
			UpdateState = context => string.Equals(
				context.ResourceSnapshot.State?.Text,
				KnownResourceStates.Running,
				StringComparison.OrdinalIgnoreCase)
				? ResourceCommandState.Enabled
				: ResourceCommandState.Disabled,
		};
	}

	// Resolve and confine an upload candidate to the repository data directory.
	private static bool TryResolveDataFile(
		string appHostDirectory,
		string? requestedFile,
		out string dataRoot,
		out string error)
	{
		dataRoot = Path.GetFullPath(Path.Combine(appHostDirectory, "data"));
		error = string.Empty;

		if (string.IsNullOrWhiteSpace(requestedFile))
		{
			error = "A data-relative file path is required.";
			return false;
		}

		if (Path.IsPathFullyQualified(requestedFile))
		{
			error = "The file path must be relative to the repository data directory.";
			return false;
		}

		string candidate;
		try
		{
			candidate = Path.GetFullPath(Path.Combine(dataRoot, requestedFile));
		}
		catch (Exception exception) when (
			exception is ArgumentException or NotSupportedException or PathTooLongException)
		{
			error = "The file path is invalid.";
			return false;
		}

		var comparison = OperatingSystem.IsWindows()
			? StringComparison.OrdinalIgnoreCase
			: StringComparison.Ordinal;
		var dataPrefix = dataRoot.EndsWith(Path.DirectorySeparatorChar)
			? dataRoot
			: dataRoot + Path.DirectorySeparatorChar;

		if (!candidate.StartsWith(dataPrefix, comparison))
		{
			error = "The file path resolves outside the repository data directory.";
			return false;
		}

		if (!File.Exists(candidate))
		{
			error = "The file does not exist or is not a regular file.";
			return false;
		}

		var current = dataRoot;
		var relativePath = Path.GetRelativePath(dataRoot, candidate);
		foreach (var segment in relativePath.Split(
			[Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar],
			StringSplitOptions.RemoveEmptyEntries))
		{
			current = Path.Combine(current, segment);
			FileSystemInfo entry = Directory.Exists(current)
				? new DirectoryInfo(current)
				: new FileInfo(current);
			entry.Refresh();
			if (entry.LinkTarget is not null || entry.Attributes.HasFlag(FileAttributes.ReparsePoint))
			{
				error = "The file path must not contain symbolic links or reparse points.";
				return false;
			}
		}

		return true;
	}

	// Launch the Perl adapter, drain bounded output, and kill its process tree on cancellation.
	private static async Task<ExecuteCommandResult> RunBlobUploaderAsync(
		string appHostDirectory,
		string dataRoot,
		string requestedFile,
		string? requestedContainer,
		string connectionString,
		CancellationToken cancellationToken)
	{
		const int outputLimit = 64 * 1024;
		var scriptPath = Path.Combine(appHostDirectory, "apphosts", "scripts", "blob-uploader.pl");
		var startInfo = new ProcessStartInfo
		{
			FileName = OperatingSystem.IsWindows() ? "perl.exe" : "perl",
			WorkingDirectory = Path.GetDirectoryName(scriptPath)!,
			UseShellExecute = false,
			RedirectStandardOutput = true,
			RedirectStandardError = true,
			CreateNoWindow = true,
		};
		startInfo.ArgumentList.Add(scriptPath);
		startInfo.ArgumentList.Add("--file");
		startInfo.ArgumentList.Add(requestedFile);
		startInfo.ArgumentList.Add("--data-root");
		startInfo.ArgumentList.Add(dataRoot);
		if (!string.IsNullOrEmpty(requestedContainer))
		{
			startInfo.ArgumentList.Add("--container");
			startInfo.ArgumentList.Add(requestedContainer);
		}
		startInfo.Environment["BLOBS_CONNECTIONSTRING"] = connectionString;

		using var process = new Process { StartInfo = startInfo };
		try
		{
			if (!process.Start())
			{
				return CommandResults.Failure("Unable to start the Blob uploader.");
			}
		}
		catch (Exception exception) when (exception is Win32Exception or InvalidOperationException)
		{
			return CommandResults.Failure("Unable to start the Blob uploader.");
		}

		var stdoutTask = ReadBoundedAsync(process.StandardOutput, outputLimit);
		var stderrTask = ReadBoundedAsync(process.StandardError, outputLimit);

		try
		{
			await process.WaitForExitAsync(cancellationToken);
		}
		catch (OperationCanceledException)
		{
			if (!process.HasExited)
			{
				process.Kill(entireProcessTree: true);
			}

			await process.WaitForExitAsync(CancellationToken.None);
			await Task.WhenAll(stdoutTask, stderrTask);
			return CommandResults.Canceled();
		}

		var stdout = await stdoutTask;
		var stderr = await stderrTask;
		var output = BoundCommandOutput(
			SanitizeCommandOutput(
				string.Join(Environment.NewLine, new[] { stdout, stderr }.Where(value => value.Length > 0)),
				connectionString),
			outputLimit);

		if (process.ExitCode == 0)
		{
			return CommandResults.Success("Blob uploaded.", output, CommandResultFormat.Text);
		}

		return CommandResults.Failure(
			"Blob upload failed.",
			string.IsNullOrEmpty(output) ? "The uploader returned no diagnostic output." : output,
			CommandResultFormat.Text);
	}

	// Drain the stream to avoid child blocking while retaining only bounded diagnostics.
	private static async Task<string> ReadBoundedAsync(StreamReader reader, int limit)
	{
		var output = new StringBuilder(Math.Min(limit, 4096));
		var buffer = new char[4096];
		var truncated = false;
		int read;

		while ((read = await reader.ReadAsync(buffer.AsMemory())) > 0)
		{
			var remaining = limit - output.Length;
			if (remaining > 0)
			{
				output.Append(buffer, 0, Math.Min(read, remaining));
			}

			truncated |= read > remaining;
		}

		if (truncated)
		{
			const string marker = "...[truncated]";
			var markerLength = Environment.NewLine.Length + marker.Length;
			output.Length = Math.Min(output.Length, Math.Max(0, limit - markerLength));
			output.AppendLine().Append(marker);
		}

		return output.ToString().Trim();
	}

	// Cap combined stdout and stderr, including the truncation marker.
	private static string BoundCommandOutput(string output, int limit)
	{
		if (output.Length <= limit)
		{
			return output;
		}

		const string marker = "...[truncated]";
		var prefixLength = Math.Max(0, limit - Environment.NewLine.Length - marker.Length);
		return string.Concat(output.AsSpan(0, prefixLength), Environment.NewLine, marker);
	}

	// Remove the child-only secret and unsafe control characters from dashboard results.
	private static string SanitizeCommandOutput(string output, string connectionString)
	{
		var redacted = output.Replace(connectionString, "[REDACTED]", StringComparison.Ordinal);
		var sanitized = new StringBuilder(redacted.Length);
		foreach (var character in redacted)
		{
			sanitized.Append(character is '\r' or '\n' or '\t' || !char.IsControl(character)
				? character
				: '?');
		}

		return sanitized.ToString().Trim();
	}
}