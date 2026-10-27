#!/bin/bash
pkill -f opera-proxy 2>/dev/null
sleep 1
nohup /home/ubuntu/game-factory/bin/opera-proxy -country AM -bind-address 127.0.0.1:18080 > /home/ubuntu/game-factory/proxy.log 2>&1 &
sleep 3
ps aux | grep opera-proxy | grep -v grep
