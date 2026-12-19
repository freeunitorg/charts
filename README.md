# FreeUnit Helm charts

Helm charts for [FreeUnit](https://github.com/freeunitorg/freeunit), the community LTS fork of NGINX Unit.
Chart versions are independent of the server version: each chart carries its own `version`, and `appVersion` names the FreeUnit release it was tested with.

| Chart | What it is |
|---|---|
| [`charts/freeunit`](charts/freeunit) | Reference chart: configuration from a ConfigMap, read-only root file system, non-root user. Tested on kind in CI. |

```bash
helm install web charts/freeunit
```

Not published to a chart repository yet; install from a checkout.

## Contributing

CI runs `helm lint --strict` and installs the chart on a kind cluster (`.github/workflows/helm-kind.yml`).
Changes to a chart need its `version` bumped in `Chart.yaml`.

## License

Apache License 2.0, see [LICENSE](LICENSE).
