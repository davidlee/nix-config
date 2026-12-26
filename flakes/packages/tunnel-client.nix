# OpenAI's Secure MCP Tunnel client: serves a local MCP server to ChatGPT,
# Codex and the Responses API without an inbound port.
#
# Upstream's archives bundle a pinned `cloudflared` for the --cloudflared.*
# modes. Not packaged: pass --cloudflared.path to use one.
#
# To bump: change version, then re-derive hash and vendorHash.
{
  lib,
  buildGoModule,
  fetchFromGitHub,
  versionCheckHook,
}:
buildGoModule (finalAttrs: {
  pname = "tunnel-client";
  version = "0.0.23";

  src = fetchFromGitHub {
    owner = "openai";
    repo = "tunnel-client";
    tag = "v${finalAttrs.version}";
    hash = "sha256-TApZt1K3jn0NGGT/bgE3WkNtJZUxBvfj6V4jncyVj+c=";
  };
  vendorHash = "sha256-XhGvIzFIJY9RLnUcK52IETfSfr9N4nFZ31G7NGGyGwk=";

  subPackages = ["cmd/client"];
  env.CGO_ENABLED = 0;
  ldflags = ["-s" "-w" "-X github.com/openai/tunnel-client/pkg/version.GitSHA=${finalAttrs.src.tag}"];

  postInstall = ''
    mv $out/bin/client $out/bin/tunnel-client
  '';

  nativeInstallCheckInputs = [versionCheckHook];
  doInstallCheck = true;

  meta = {
    description = "Customer-run client for OpenAI's Secure MCP Tunnel";
    homepage = "https://github.com/openai/tunnel-client";
    license = lib.licenses.asl20;
    mainProgram = "tunnel-client";
  };
})
