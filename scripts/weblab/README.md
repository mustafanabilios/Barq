# What can a browser take?

Serves the same bytes to a real Chrome in every way a browser knows, and measures. Used to choose the way for Barq on a computer (`plans/1.4-computer.md`).

    npm i ws node-datachannel @fails-components/webtransport @fails-components/webtransport-transport-http3-quiche
    openssl ecparam -name prime256v1 -genkey -noout -out k.pem
    openssl req -new -x509 -key k.pem -out c.pem -days 10 -subj /CN=barq -addext subjectAltName=IP:127.0.0.1
    node server.mjs &
    python3 speed.py          # speeds
    python3 secure_page.py    # an https page that pulls from a device on the local network (put this machine's address in place of LOCAL_IP)

The keys are thrown away afterwards and never go into the repo.
