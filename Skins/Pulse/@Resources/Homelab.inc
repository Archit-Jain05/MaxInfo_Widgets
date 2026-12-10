; Where the Homelab card reads from. Kept when Pulse updates.
[Variables]
; The dashboard's address: on your tailnet http://homelab, or a public https:// address
HomelabUrl=http://homelab
; A read-only key from the dashboard's Widgets page (Make a widget key). It can only read the summary.
HomelabKey=

; Only for a public address behind Cloudflare Access: a service token (Zero Trust, Access, Service Auth). Replace the
; two lines below with  AccessIdHeader=CF-Access-Client-Id: <client id>  and
;   AccessSecretHeader=CF-Access-Client-Secret: <client secret>
; Until then they hold harmless headers: Rainmeter can't send an empty one (the request fails as if the server were down).
AccessIdHeader=X-Homelab-Widget: 1
AccessSecretHeader=X-Homelab-Widget-Access: none
