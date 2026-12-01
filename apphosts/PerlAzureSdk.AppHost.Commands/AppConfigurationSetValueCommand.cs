using System.Globalization;
using System.Net.Http.Headers;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Aspire.Hosting;
using Aspire.Hosting.ApplicationModel;
using Aspire.Hosting.Azure;

namespace PerlAzureSdk.AppHost.Commands;

/// <summary>
/// Adds a bounded key-value command to an Azure App Configuration resource.
/// </summary>
public static class AppConfigurationSetValueCommand
{
	private const int MaximumKeyValueBytes = 10 * 1024;
	private const int MaximumResponseBytes = 64 * 1024;
	private const string ApiVersion = "1.0";

	/// <summary>
	/// Adds a command that creates or replaces one App Configuration key-value.
	/// </summary>
	/// <param name="configuration">App Configuration resource that supplies the connection string.</param>
	/// <returns>The App Configuration resource builder for further configuration.</returns>
	public static IResourceBuilder<AzureAppConfigurationResource> WithSetValueCommand(
		this IResourceBuilder<AzureAppConfigurationResource> configuration)
	{
		ArgumentNullException.ThrowIfNull(configuration);

		return configuration.WithCommand(
			name: "set-value",
			displayName: "Set value",
			executeCommand: async context =>
			{
				var key = context.Arguments.GetString("key");
				var value = context.Arguments.GetString("value");
				var label = NormalizeOptional(context.Arguments.GetString("label"));
				var contentType = NormalizeOptional(context.Arguments.GetString("content-type"));

				if (!TryCreateRequestBody(key, value, label, contentType, out var body, out var error))
				{
					return CommandResults.Failure(error);
				}

				string? connectionString;
				try
				{
					connectionString = await configuration.Resource.ConnectionStringExpression
						.GetValueAsync(context.CancellationToken);
				}
				catch (OperationCanceledException)
				{
					return CommandResults.Canceled();
				}

				if (!TryParseConnectionString(connectionString, out var connection, out error))
				{
					return CommandResults.Failure(error);
				}

				return await SetValueAsync(
					connection,
					key!,
					value!,
					label,
					body,
					context.CancellationToken);
			},
			commandOptions: CreateOptions());
	}

	private static CommandOptions CreateOptions()
	{
		return new CommandOptions
		{
			Description = "Create or replace one App Configuration key-value.",
			IconName = "Key",
			Arguments =
			[
				new InteractionInput
				{
					Name = "key",
					Label = "Key",
					Description = "Case-sensitive configuration key. Percent signs are not supported.",
					InputType = InputType.Text,
					Required = true,
					MaxLength = MaximumKeyValueBytes,
				},
				new InteractionInput
				{
					Name = "value",
					Label = "Value",
					Description = "Configuration value. Store secrets in Key Vault instead.",
					InputType = InputType.Text,
					Required = true,
					MaxLength = MaximumKeyValueBytes,
				},
				new InteractionInput
				{
					Name = "label",
					Label = "Label",
					Description = "Optional environment or version label.",
					InputType = InputType.Text,
					Required = false,
					MaxLength = MaximumKeyValueBytes,
				},
				new InteractionInput
				{
					Name = "content-type",
					Label = "Content type",
					Description = "Optional media type describing the value.",
					InputType = InputType.Text,
					Required = false,
					MaxLength = 1024,
				},
			],
			ValidateArguments = context =>
			{
				var key = context.Inputs.GetString("key");
				var value = context.Inputs.GetString("value");
				var label = NormalizeOptional(context.Inputs.GetString("label"));
				var contentType = NormalizeOptional(context.Inputs.GetString("content-type"));
				if (!TryCreateRequestBody(key, value, label, contentType, out _, out var error))
				{
					context.AddValidationError("key", error);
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

	private static string? NormalizeOptional(string? value)
	{
		return string.IsNullOrWhiteSpace(value) ? null : value;
	}

	private static bool TryCreateRequestBody(
		string? key,
		string? value,
		string? label,
		string? contentType,
		out byte[] body,
		out string error)
	{
		body = [];
		error = string.Empty;

		if (string.IsNullOrEmpty(key))
		{
			error = "A key is required.";
			return false;
		}

		if (key is "." or ".." || key.Contains('%', StringComparison.Ordinal))
		{
			error = "The key must not be '.', '..', or contain a percent sign.";
			return false;
		}

		if (value is null)
		{
			error = "A value is required.";
			return false;
		}

		if (ContainsControlCharacter(key)
			|| ContainsControlCharacter(value)
			|| ContainsControlCharacter(label)
			|| ContainsControlCharacter(contentType))
		{
			error = "Key-value fields must not contain control characters.";
			return false;
		}

		var payload = new Dictionary<string, string>(StringComparer.Ordinal)
		{
			["value"] = value,
		};
		if (contentType is not null)
		{
			payload["content_type"] = contentType;
		}

		body = JsonSerializer.SerializeToUtf8Bytes(payload);
		var combinedBytes = Encoding.UTF8.GetByteCount(key)
			+ Encoding.UTF8.GetByteCount(label ?? string.Empty)
			+ body.Length;
		if (combinedBytes > MaximumKeyValueBytes)
		{
			error = "The key-value and its attributes must not exceed 10 KiB.";
			body = [];
			return false;
		}

		return true;
	}

	private static bool ContainsControlCharacter(string? value)
	{
		return value?.Any(character => char.IsControl(character)) == true;
	}

	private static bool TryParseConnectionString(
		string? connectionString,
		out AppConfigurationConnection connection,
		out string error)
	{
		connection = default;
		error = string.Empty;
		if (string.IsNullOrEmpty(connectionString))
		{
			error = "App Configuration is not ready.";
			return false;
		}

		if (connectionString.Length > 8192 || ContainsControlCharacter(connectionString))
		{
			error = "App Configuration supplied an invalid connection string.";
			return false;
		}

		var fields = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
		foreach (var part in connectionString.Split(';', StringSplitOptions.RemoveEmptyEntries))
		{
			var separator = part.IndexOf('=');
			if (separator <= 0 || separator == part.Length - 1
				|| !fields.TryAdd(part[..separator], part[(separator + 1)..]))
			{
				error = "App Configuration supplied an invalid connection string.";
				return false;
			}
		}

		if (!fields.TryGetValue("Endpoint", out var endpointText)
			|| !Uri.TryCreate(endpointText, UriKind.Absolute, out var endpoint)
			|| endpoint.Scheme is not ("http" or "https")
			|| (endpoint.Scheme == Uri.UriSchemeHttp && !endpoint.IsLoopback)
			|| !string.IsNullOrEmpty(endpoint.UserInfo)
			|| !string.IsNullOrEmpty(endpoint.Query)
			|| !string.IsNullOrEmpty(endpoint.Fragment)
			|| !fields.TryGetValue("Id", out var id)
			|| string.IsNullOrEmpty(id)
			|| !fields.TryGetValue("Secret", out var secretText)
			|| !TryDecodeSecret(secretText, out var secret))
		{
			error = "App Configuration supplied an invalid connection string.";
			return false;
		}

		connection = new AppConfigurationConnection(endpoint, id, secret);
		return true;
	}

	private static bool TryDecodeSecret(string value, out byte[] secret)
	{
		try
		{
			secret = Convert.FromBase64String(value);
			return secret.Length > 0;
		}
		catch (FormatException)
		{
			secret = [];
			return false;
		}
	}

	private static async Task<ExecuteCommandResult> SetValueAsync(
		AppConfigurationConnection connection,
		string key,
		string value,
		string? label,
		byte[] body,
		CancellationToken cancellationToken)
	{
		var query = label is null
			? $"api-version={ApiVersion}"
			: $"label={Uri.EscapeDataString(label)}&api-version={ApiVersion}";
		var requestUri = new Uri(
			connection.Endpoint,
			$"kv/{Uri.EscapeDataString(key)}?{query}");

		using var request = new HttpRequestMessage(HttpMethod.Put, requestUri)
		{
			Content = new ByteArrayContent(body),
		};
		request.Content.Headers.ContentType = new MediaTypeHeaderValue(
			"application/vnd.microsoft.appconfig.kv+json");
		if (connection.Endpoint.Scheme == Uri.UriSchemeHttps)
		{
			SignRequest(request, body, connection);
		}

		try
		{
			using var client = new HttpClient { Timeout = TimeSpan.FromSeconds(30) };
			using var response = await client.SendAsync(
				request,
				HttpCompletionOption.ResponseHeadersRead,
				cancellationToken);
			if (!response.IsSuccessStatusCode)
			{
				return CommandResults.Failure(
					$"App Configuration rejected the value (HTTP {(int)response.StatusCode}).");
			}

			var responseBody = await ReadBoundedAsync(response.Content, cancellationToken);
			if (!ResponseMatches(responseBody, key, value, label))
			{
				return CommandResults.Failure("App Configuration returned an unexpected response.");
			}

			var output = string.Join(
				Environment.NewLine,
				$"key={key}",
				$"label={label ?? "<none>"}",
				"value=<set>",
				"etag=<set>");
			return CommandResults.Success(
				"App Configuration value set.",
				output,
				CommandResultFormat.Text);
		}
		catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
		{
			return CommandResults.Canceled();
		}
		catch (Exception exception) when (
			exception is HttpRequestException or TaskCanceledException or InvalidDataException or JsonException)
		{
			return CommandResults.Failure("Unable to set the App Configuration value.");
		}
	}

	private static void SignRequest(
		HttpRequestMessage request,
		byte[] body,
		AppConfigurationConnection connection)
	{
		var timestamp = DateTimeOffset.UtcNow.ToString("R", CultureInfo.InvariantCulture);
		var contentHash = Convert.ToBase64String(SHA256.HashData(body));
		const string signedHeaders = "x-ms-date;host;x-ms-content-sha256";
		var stringToSign = string.Join(
			'\n',
			request.Method.Method,
			request.RequestUri!.PathAndQuery,
			$"{timestamp};{request.RequestUri.Authority};{contentHash}");
		var signature = Convert.ToBase64String(HMACSHA256.HashData(
			connection.Secret,
			Encoding.ASCII.GetBytes(stringToSign)));

		request.Headers.Host = request.RequestUri.Authority;
		request.Headers.TryAddWithoutValidation("x-ms-date", timestamp);
		request.Headers.TryAddWithoutValidation("x-ms-content-sha256", contentHash);
		request.Headers.TryAddWithoutValidation(
			"Authorization",
			$"HMAC-SHA256 Credential={connection.Id}&SignedHeaders={signedHeaders}&Signature={signature}");
	}

	private static async Task<byte[]> ReadBoundedAsync(
		HttpContent content,
		CancellationToken cancellationToken)
	{
		await using var stream = await content.ReadAsStreamAsync(cancellationToken);
		using var output = new MemoryStream();
		var buffer = new byte[4096];
		int read;
		while ((read = await stream.ReadAsync(buffer, cancellationToken)) > 0)
		{
			if (output.Length + read > MaximumResponseBytes)
			{
				throw new InvalidDataException("Response exceeded the command limit.");
			}

			output.Write(buffer, 0, read);
		}

		return output.ToArray();
	}

	private static bool ResponseMatches(byte[] responseBody, string key, string value, string? label)
	{
		using var document = JsonDocument.Parse(responseBody, new JsonDocumentOptions { MaxDepth = 16 });
		var root = document.RootElement;
		return root.TryGetProperty("key", out var returnedKey)
			&& returnedKey.GetString() == key
			&& root.TryGetProperty("value", out var returnedValue)
			&& returnedValue.GetString() == value
			&& root.TryGetProperty("etag", out var etag)
			&& !string.IsNullOrEmpty(etag.GetString())
			&& root.TryGetProperty("label", out var returnedLabel)
			&& (returnedLabel.ValueKind == JsonValueKind.Null ? label is null : returnedLabel.GetString() == label);
	}

	private readonly record struct AppConfigurationConnection(Uri Endpoint, string Id, byte[] Secret);
}