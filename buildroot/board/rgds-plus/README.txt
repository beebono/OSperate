dsOS card folder

Put these files in this folder to turn on networking during bring-up:

wifi.conf        a wpa_supplicant network block for your Wi-Fi network
authorized_keys  your SSH public key, for root login without a password

Each boot writes logs/boot.txt and logs/dmesg.txt here. The previous boot's
copies are kept as boot.1.txt and dmesg.1.txt.
