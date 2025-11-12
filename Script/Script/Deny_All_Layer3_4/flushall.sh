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


# Block all inbound connections
iptables -A INPUT -p tcp --dport 22 -j ACCEPT
iptables -A INPUT -j ACCEPT


# Save iptables rules
/sbin/iptables-save
