# website-target.sh — sourced, not run (#0737). The one place the website
# deploy target lives; sourced by deploy-website.sh and release-preflight.sh.
#
# `photon` is an ~/.ssh/config alias. website/README.md "Deployment" names
# the same target; keep it in step.

SWITCHYARD_WEBSITE_HOST=photon
SWITCHYARD_WEBSITE_PATH=/var/www/vhosts/switchyard.sstools.co
