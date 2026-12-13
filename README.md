# Cloudbreak Pipeline -- Layers

![banner](banner.jpeg)

**Difficulty: Veteran tier.** The seventh box of **Cloudbreak
Pipeline**, a new 8-tier red-team game -- a separate ladder from
[The Halcyon Protocol](https://github.com/A3lxq?tab=repositories&q=synnefo-)
series, telling one escalating cloud-native/DevOps-flavored red-team
engagement against the fictional "Nimbus Freight" logistics startup.

This box: Docker image layer archaeology. A CI build-artifact server
exposes a downloaded tarball of numbered build layers; a secret added
in an early layer, then "deleted" in a later layer via a real
OCI/OverlayFS whiteout marker, is still fully recoverable from the
early layer's own tarball directory -- deleting a file in a later
layer never scrubs the earlier layer's own copy. SSH foothold via the
recovered credential, then a sudo/GTFOBins (`awk`) privilege
escalation to root. 10 real flags, no decoys.

> "Nobody built this to be attacked. It just never occurred to anyone
> that old layers are old evidence." — Dana Okafor's note on Ticket 7;
> see [`STORY.md`](STORY.md) for the full case file.

## Running it

This box is built and provisioned per-team by
[ctf-orchestrator](https://github.com/A3lxq/CTF-orchestrator) (Docker
or Kubernetes backend) -- this repo holds the box's own source
(`docker/Dockerfile`, `docker/app/`, the per-team `CTF_SECRET`/HMAC
flag scheme) which the orchestrator pulls in as a git submodule under
its own `boxes-src/cloudbreak-veteran-layers/`.

To build and run it standalone for testing:
```bash
cd docker
docker build -t ctf-boxes/cloudbreak-veteran-layers:latest .
docker run -d -e CTF_SECRET=<any-string> -p 5000:5000 -p 22:22 \
    ctf-boxes/cloudbreak-veteran-layers:latest
```

## More

- [`STORY.md`](STORY.md) — the in-universe case file
