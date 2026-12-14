# Replace poky's /etc/network/interfaces: fixed IPs on eth0 + wlan0.
# Change the addresses in local.conf, e.g. ODROID_ETH_IP = "192.168.73.50"
FILESEXTRAPATHS:prepend := "${THISDIR}/files:"

ODROID_ETH_IP ?= "192.168.73.116"
ODROID_WIFI_IP ?= "192.168.73.117"
ODROID_NETMASK ?= "255.255.255.0"
ODROID_GATEWAY ?= "192.168.73.1"
ODROID_DNS ?= "192.168.73.1"

do_install:append() {
	sed -i -e 's|@ETH_IP@|${ODROID_ETH_IP}|g' \
	       -e 's|@WIFI_IP@|${ODROID_WIFI_IP}|g' \
	       -e 's|@NETMASK@|${ODROID_NETMASK}|g' \
	       -e 's|@GATEWAY@|${ODROID_GATEWAY}|g' \
	       -e 's|@DNS@|${ODROID_DNS}|g' \
	       ${D}${sysconfdir}/network/interfaces
}
