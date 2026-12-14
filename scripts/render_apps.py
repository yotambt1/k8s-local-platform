"""Render every Helm-based ArgoCD Application in gitops/apps with its inline values.

`helm template` validates the values against each chart's JSON schema, so a wrong
key fails here in seconds instead of as an endless "Unknown" sync in the cluster.
Output goes to rendered/<app>.yaml for kubeconform.
"""

import pathlib
import subprocess
import sys
import tempfile

import yaml

root = pathlib.Path(__file__).resolve().parent.parent
out = root / "rendered"
out.mkdir(exist_ok=True)
failed = []

for f in sorted((root / "gitops" / "apps").glob("*.yaml")):
    app = yaml.safe_load(f.read_text())
    src = app["spec"]["source"]
    if "chart" not in src:
        continue  # plain manifests from this repo, validated by kubeconform directly
    name = app["metadata"]["name"]
    values = src.get("helm", {}).get("valuesObject", {})
    with tempfile.NamedTemporaryFile("w", suffix=".yaml", delete=False) as tmp:
        yaml.safe_dump(values, tmp)
    cmd = [
        "helm", "template", name, src["chart"],
        "--repo", src["repoURL"], "--version", str(src["targetRevision"]),
        "--namespace", app["spec"]["destination"]["namespace"],
        "-f", tmp.name,
        # ArgoCD tells Helm which APIs the cluster has; offline we declare the CRDs
        # that kube-prometheus-stack installs, so charts render their ServiceMonitors.
        "--api-versions", "monitoring.coreos.com/v1",
        "--api-versions", "monitoring.coreos.com/v1/ServiceMonitor",
    ]
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0:
        failed.append(name)
        print(f"FAIL {name} ({src['chart']} {src['targetRevision']}):\n{r.stderr}")
    else:
        (out / f"{name}.yaml").write_text(r.stdout)
        print(f"ok   {name} ({src['chart']} {src['targetRevision']})")

sys.exit(1 if failed else 0)
