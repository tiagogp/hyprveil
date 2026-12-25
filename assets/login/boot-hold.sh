#!/bin/sh
# Plymouth has let go of the graphics card but still shows its last picture. End it
# once a compositor is drawing, or after a while, so a text login is never covered.
tries=0
while [ "$tries" -lt 120 ]; do
    for socket in /run/user/*/wayland-*; do
        if [ -S "$socket" ]; then
            sleep 2
            exec plymouth quit --retain-splash
        fi
    done
    tries=$((tries + 1))
    sleep 0.1
done
exec plymouth quit
