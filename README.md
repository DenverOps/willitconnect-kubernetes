Will It Connect? — Kubernetes Edition
======================================

This is a Kubernetes-ready fork of [willitconnect](https://github.com/krujos/willitconnect),
originally built for deployment to Cloud Foundry (see `manifest.yml`, kept here for
reference). This project adds a container image and a Helm chart so the same
Spring Boot app can run on Kubernetes behind an existing Istio ingress gateway.

What was added on top of the original app
-------------------------------------------
- `Dockerfile` / `.dockerignore` — multi-stage build. The build stage runs the
  project's existing `./gradlew assemble` (which builds the React/webpack
  frontend and the Spring Boot jar); the runtime stage is a slim JRE 25 image
  running as a non-root user.
- `charts/willitconnect/` — a Helm chart (Deployment, Service, ServiceAccount,
  optional HPA, and an Istio `VirtualService`).
- `src/main/resources/application.properties` — added
  `management.endpoint.health.probes.enabled=true` (and the related
  liveness/readiness state flags) so Spring Boot's Kubernetes health groups
  are always on, rather than relying on platform auto-detection. This exposes
  `/actuator/health/liveness` and `/actuator/health/readiness`, which the
  Deployment's probes use.

Everything else (the Java source, the React frontend, the Gradle/Maven
build files) is unchanged from the original project.

Building the image
-------------------
```bash
docker build -t willitconnect:1.0.13 .
```

The build stage needs network access (it downloads the Gradle distribution,
a Node.js toolchain via the Gradle node plugin, npm packages, and Maven
Central dependencies), so expect the first build to take a few minutes.
Docker layer caching (via the `--mount=type=cache` directives already in the
Dockerfile) makes subsequent builds much faster.

If you're using a local cluster (kind/minikube) rather than a registry, load
the image directly instead of pushing it, e.g.:
```bash
kind load docker-image willitconnect:1.0.13
# or
minikube image load willitconnect:1.0.13
```

Deploying with Helm
--------------------
The chart lives at `charts/willitconnect`. It assumes Istio is already
installed on the target cluster and that an Istio `Gateway` you want to
reuse already exists — the chart only creates a `VirtualService` that
attaches to it, matching your setup.

Required values (no sane default exists for these, so the chart intentionally
fails to render without them):

| Value | Example | Meaning |
|---|---|---|
| `istio.virtualService.gateway` | `istio-system/istio-ingressgateway` | Name (optionally `namespace/name`) of the existing Gateway to attach to |
| `istio.virtualService.hosts` | `[willitconnect.example.com]` | Hostname(s) routed to this app |

Example install:
```bash
helm install willitconnect ./charts/willitconnect \
  --set image.repository=willitconnect \
  --set image.tag=1.0.13 \
  --set istio.virtualService.gateway=istio-system/istio-ingressgateway \
  --set istio.virtualService.hosts[0]=willitconnect.example.com
```

Or put those in your own values file and run:
```bash
helm install willitconnect ./charts/willitconnect -f my-values.yaml
```

Upgrading after a change:
```bash
helm upgrade willitconnect ./charts/willitconnect -f my-values.yaml
```

### Testing without Istio

`charts/willitconnect/values-local.yaml` is an example override for a local
cluster (kind/minikube) that doesn't have Istio installed — it disables the
VirtualService and switches the Service to `NodePort`:
```bash
helm install willitconnect ./charts/willitconnect -f charts/willitconnect/values-local.yaml
kubectl port-forward svc/willitconnect 8080:80
```
Then open http://localhost:8080.

Validating the chart
----------------------
```bash
helm lint charts/willitconnect \
  --set istio.virtualService.gateway=istio-system/istio-ingressgateway \
  --set istio.virtualService.hosts[0]=willitconnect.example.com

helm template willitconnect charts/willitconnect \
  --set istio.virtualService.gateway=istio-system/istio-ingressgateway \
  --set istio.virtualService.hosts[0]=willitconnect.example.com
```
Both of these were already run against this chart and produced valid
manifests. The Docker build itself was not run in this environment (the
Docker daemon wasn't running on this machine), so build it once locally
before you push/load it anywhere — and Kubernetes/kind/minikube weren't
available here either, so the chart hasn't been installed against a live
cluster yet.

Notes / things you may want to adjust
----------------------------------------
- `image.repository` in `values.yaml` defaults to `willitconnect` with no
  registry prefix — update it to wherever you actually push images
  (e.g. `ghcr.io/yourorg/willitconnect`).
- Resource requests/limits, replica count, and autoscaling in `values.yaml`
  are reasonable starting points, not measured — tune them once you see real
  usage.
- The original Cloud Foundry `manifest.yml` and the Node.js `server.js`
  dev-mode backend are both still present but unused by the container image;
  remove them if you don't need them anymore.
