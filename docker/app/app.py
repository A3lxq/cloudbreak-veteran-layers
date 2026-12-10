"""
Nimbus Freight -- internal CI build-artifact server. Flask app, port 5000
(published). This box's headline technique is Docker image LAYER
ARCHAEOLOGY: entrypoint.sh (not this app) synthesizes a build artifact
tarball, nimbus-build-artifact.tar, containing several numbered layer
directories that genuinely mimic Docker's own real OverlayFS layer-diff
convention -- a file a layer adds just sits there as a plain file, and a
file a LATER layer "deletes" is a zero-length ".wh.<name>" whiteout
marker (the real, exact convention Docker/OCI tar layers themselves use
-- see entrypoint.sh for the full explanation). A secret added in an
early layer is still sitting in that layer's own directory even though a
later layer whites it out -- the naive "final merged state" view never
shows it, but the tarball itself still has it, because deleting a file
in OverlayFS never scrubs the earlier layer's own copy.

This app just serves plain static recon pages and the artifact download
-- no app-level vulnerability here, unlike the other Cloudbreak boxes.
The puzzle lives entirely inside the tarball.
"""
import os

from flask import Flask, Response, render_template, send_from_directory

from generate_flags import flag_for

SECRET = os.environ["CTF_SECRET"]
ARTIFACT_DIR = "/opt/app/static/artifacts"
ARTIFACT_NAME = "nimbus-build-artifact.tar"

app = Flask(__name__)


def flag(n):
    return flag_for(SECRET, n)


@app.route("/")
def index():
    return render_template("index.html")


@app.route("/docs")
def docs():
    # flag1: left in a comment by whoever wrote this page, same as every
    # other "temporary" internal docs page nobody ever cleans up.
    return render_template("docs.html", flag1=flag(1))


@app.route("/changelog")
def changelog():
    # flag2: an ops aside that also doubles as the hint toward where the
    # build-artifact download link is and what it's for.
    return render_template(
        "changelog.html",
        flag2=flag(2),
        artifact_url=f"/artifacts/{ARTIFACT_NAME}",
        artifact_path=f"/artifacts/{ARTIFACT_NAME}",
    )


@app.route("/artifacts/<path:filename>")
def artifacts(filename):
    return send_from_directory(ARTIFACT_DIR, filename, as_attachment=True)


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)
