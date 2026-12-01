var builder = DistributedApplication.CreateBuilder(args);

builder.AddPerlScript(
    "perl-test-success",
    "../../tests/aspire/fixtures",
    "success.pl")
    .WithExplicitStart();

builder.AddPerlScript(
    "perl-test-failure",
    "../../tests/aspire/fixtures",
    "failure.pl")
    .WithExplicitStart();

builder.AddPerlScript(
    "perl-test-timeout",
    "../../tests/aspire/fixtures",
    "timeout.pl")
    .WithExplicitStart();

builder.Build().Run();