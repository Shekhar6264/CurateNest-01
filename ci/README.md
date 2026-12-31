# CurateNest delivery with GitHub Actions

Open **Actions → CurateNest CI/CD** on GitHub. A pull request targeting main runs
tests, the Vite build, Compose validation and a simulated deployment. A push
to main also builds both images and publishes them to the private Docker Hub
repository with tags `gha-server-<full SHA>` and `gha-client-<full SHA>`.
Use **Run workflow** on main to repeat a failed build.

EC2 checks the current public main SHA every 45–50 seconds after the previous
check finishes. It waits for both tags, checks their revision labels, records
the running images, then replaces only the server and client using their
image digests. A brief interruption is possible. GitHub checks the revision
at https://nexthire.live/revision.txt and verifies the homepage and API.
New pushes can supersede older releases. Cancelling a run after both images
are published does not retract the images or stop the EC2 timer.

## One-time setup

1. Save a Docker Hub read/write token as the GitHub Actions secret
   `DOCKERHUB_TOKEN`. Protect main and restrict who can edit workflows.
2. Keep the existing Ubuntu deployment in `~/CurateNest-01` with the
   `curatenest-3000` Compose project, MongoDB, Caddy, and its local environment.
   The ubuntu user needs Docker access and a Docker Hub login with read access.
   Keep the Jenkins release job disabled. Use SSH from your own trusted IP.
3. From a reviewed copy of this directory on EC2 run the following commands
   as ubuntu. Repeat installation when changing the service or deployment script.

```sh
bash deploy.sh CHECK
mkdir -p ~/.curatenest-releases
install -m 700 deploy.sh ~/.curatenest-releases/deploy.sh
sudo install -m 644 curatenest-deploy.service curatenest-deploy.timer /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now curatenest-deploy.timer
```

## Operations

Inspect `journalctl -u curatenest-deploy -n 50`, `df -Pm /`, and
`free -m`. Deployment requires 1200 MiB free disk and 200 MiB available
memory before pulling and 600 MiB free disk afterward. Monitor storage as
images accumulate. Keep the active and previous images available.

Failed health checks trigger a restore attempt. Check the logs for confirmation.
For a manual rollback, stop the timer, wait for any running deployment to finish,
then run `bash ~/.curatenest-releases/deploy.sh ROLLBACK` and restart the timer.
Rollback restores containers only. It requires network access to read main.
The handled SHA prevents repeated deployment of the failed or rolled-back
revision. Push a new fix to main to resume. A rerun with the same SHA will
not override this protection. Host configuration, secrets, volumes, and
database migrations are outside the image release process.
