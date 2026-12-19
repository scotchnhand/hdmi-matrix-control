# Security Policy

## Supported versions

Security fixes are prioritized for the latest release and the `main` branch.
Older releases may not receive fixes. Check the
[releases page](https://github.com/scotchnhand/hdmi-matrix-control/releases) for
updates.

## Reporting a vulnerability

Please report suspected vulnerabilities privately using
[GitHub security advisories](https://github.com/scotchnhand/hdmi-matrix-control/security/advisories/new)
if private reporting is enabled for this repository. If it is unavailable, open
a [GitHub issue](https://github.com/scotchnhand/hdmi-matrix-control/issues) asking
for a private contact channel. Keep vulnerability details out of public issues.

Include the affected component and version, the impact, steps to reproduce, and
any suggested mitigation. Use a mock setup when possible and remove passwords,
API tokens, device addresses, and other sensitive data from logs or screenshots.
Maintainers can use the private report to coordinate investigation and fixes.

## Deployment guidance

- Keep the matrix and web UI on a trusted network. For remote access, use a
  VPN or an authenticated HTTPS reverse proxy. Avoid exposing their ports
  directly to the internet.
- The web UI has no built-in user login. Setting `API_TOKEN` requires a token
  for control requests, but `GET /api/state` remains accessible without one.
  Restrict access at the network or proxy layer as well.
- Change the matrix's default credentials. The device protocol uses HTTP and
  Base64 encoding for login credentials, so protect the network path to the
  matrix from untrusted users.
- Keep local configuration files and Docker environment settings private.
  Avoid committing credentials or sharing them in reports. See the
  [Docker deployment guide](docs/DOCKER.md#security) for more details.
