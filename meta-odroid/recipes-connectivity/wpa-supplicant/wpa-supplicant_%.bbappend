# Bake the WiFi network into /etc/wpa_supplicant.conf (the root is read-only).
#
# Set these in build-*/conf/local.conf, which is NOT in git:
#   ODROID_WIFI_SSID = "MyNetwork"
#   ODROID_WIFI_PSK  = "my password"
# ODROID_WIFI_PSK may also be the 64-hex-digit key from `wpa_passphrase <ssid> <password>`.
# That hides the plain password, but the key alone is enough to join the network:
# treat it as just as secret.
# Any characters work except double quotes (") and newlines.

ODROID_WIFI_SSID ?= ""
ODROID_WIFI_PSK ?= ""
ODROID_WIFI_COUNTRY ?= "DK"

python () {
    if not d.getVar('ODROID_WIFI_SSID') or not d.getVar('ODROID_WIFI_PSK'):
        bb.warn("ODROID_WIFI_SSID / ODROID_WIFI_PSK not set in local.conf: the image will have no WiFi network configured")
}

# Python, not shell: the password never passes through a shell parser
python odroid_write_wpa_conf() {
    import os, re
    ssid = d.getVar('ODROID_WIFI_SSID')
    psk = d.getVar('ODROID_WIFI_PSK')
    if not ssid or not psk:
        return
    for name, val in (('ODROID_WIFI_SSID', ssid), ('ODROID_WIFI_PSK', psk)):
        if '"' in val or '\n' in val:
            bb.fatal('%s must not contain double quotes or newlines' % name)

    # 64 hex digits = precomputed key (written unquoted), otherwise a passphrase
    pskline = 'psk=' + psk if re.fullmatch(r'[0-9a-fA-F]{64}', psk) else 'psk="%s"' % psk

    path = d.expand('${D}${sysconfdir}/wpa_supplicant.conf')
    with open(path, 'w') as f:
        f.write('ctrl_interface=/var/run/wpa_supplicant\n'
                'country=%s\n\n'
                'network={\n\tssid="%s"\n\t%s\n}\n'
                % (d.getVar('ODROID_WIFI_COUNTRY'), ssid, pskline))
    os.chmod(path, 0o600)
}
do_install[postfuncs] += "odroid_write_wpa_conf"
# postfuncs are not part of the task signature: make SSID/PSK changes rebuild
do_install[vardeps] += "odroid_write_wpa_conf"
