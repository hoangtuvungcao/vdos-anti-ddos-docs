#!/bin/bash

# Reset iptables rules
iptables -F
iptables -X
iptables -t nat -F
iptables -t nat -X
iptables -t mangle -F
iptables -t mangle -X
iptables -P INPUT ACCEPT
iptables -P FORWARD ACCEPT
iptables -P OUTPUT ACCEPT

# Allow all outbound connections
iptables -A OUTPUT -j ACCEPT

# Whitelist all IPv4 addresses in whitelist.txt
for line in $(cat whitelist.txt); do
  iptables -A INPUT -s "$line" -j ACCEPT
done

# Block all inbound connections except port 22
iptables -A INPUT -p tcp --dport 22 -j ACCEPT
iptables -A INPUT -j ACCEPT -m state --state RELATED,ESTABLISHED
iptables -A INPUT -j DROP


# Save iptables rules
/sbin/iptables-save