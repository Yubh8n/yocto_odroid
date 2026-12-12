# Our system.conf, and the CA certificate that update bundles must be signed with.
# The certificate comes from the key directory next to the build directory
# (created by scripts/rauc-dev-keys.sh, not in git): ${TOPDIR}/../rauc-keys/ca.cert.pem
FILESEXTRAPATHS:prepend := "${THISDIR}/files:${TOPDIR}/../rauc-keys:"

RAUC_KEYRING_FILE = "ca.cert.pem"
