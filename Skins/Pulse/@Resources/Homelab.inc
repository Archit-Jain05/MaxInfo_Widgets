; Where the Homelab card reads from. Kept when Pulse updates.
[Variables]
; The dashboard's address: on your tailnet http://homelab, or a public https:// address
HomelabUrl=http://homelab
; A read-only key from the dashboard's Widgets page (Make a widget key). It can only read the summary.
HomelabKey=

; Only for a public address behind Cloudflare Access: a service token (Zero Trust, Access, Service Auth).
; Leave both empty on Tailscale, or when Access has a Bypass policy for /api/widget.
AccessId=
AccessSecret=
