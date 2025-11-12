#!/bin/bash

# check OS version
if [ -f /etc/redhat-release ]; then
    OS=$(cat /etc/redhat-release | awk '{print $1}')
elif [ -f /etc/os-release ]; then
    OS=$(cat /etc/os-release | grep ^ID= | awk -F '=' '{print $2}')
else
    echo "Cannot detect the OS type, exiting"
    exit 1
fi

# clear existing firewall and install iptables
if [ "$OS" == "CentOS" ]; then
    if [ -f /etc/redhat-release ]; then
        OS_VERSION=$(cat /etc/redhat-release | cut -d ' ' -f 4 | cut -d '.' -f 1)
    fi
    if [ "$OS_VERSION" == "7" ]; then
        firewall-cmd --state >/dev/null 2>&1
        firewall-cmd --remove-service=ssh --permanent >/dev/null 2>&1
        firewall-cmd --reload >/dev/null 2>&1
        systemctl stop firewalld >/dev/null 2>&1
        systemctl disable firewalld >/dev/null 2>&1
        yum install iptables-services gnutls-utils sshpass rsync -y >/dev/null 2>&1
        systemctl enable iptables >/dev/null 2>&1
        systemctl start iptables >/dev/null 2>&1
    elif [ "$OS_VERSION" == "8" ]; then
        firewall-cmd --state >/dev/null 2>&1
        firewall-cmd --remove-service=ssh --permanent >/dev/null 2>&1
        firewall-cmd --reload >/dev/null 2>&1
        systemctl stop firewalld >/dev/null 2>&1
        systemctl disable firewalld >/dev/null 2>&1
        yum install iptables-services gnutls-utils sshpass rsync -y >/dev/null 2>&1
        systemctl enable iptables >/dev/null 2>&1
        systemctl start iptables >/dev/null 2>&1
    elif [ "$OS_VERSION" == "9" ]; then
        firewall-cmd --state >/dev/null 2>&1
        firewall-cmd --remove-service=ssh --permanent >/dev/null 2>&1
        firewall-cmd --reload >/dev/null 2>&1
        systemctl stop firewalld >/dev/null 2>&1
        systemctl disable firewalld >/dev/null 2>&1
        yum install iptables-services gnutls-utils sshpass rsync -y >/dev/null 2>&1
        systemctl enable iptables >/dev/null 2>&1
        systemctl start iptables >/dev/null 2>&1
    else
        echo "Cannot detect the OS version, exiting"
        exit 1
    fi
elif [ "$OS" == "Debian" ] || [ "$OS" == "Ubuntu" ] || [ "$OS" == "ubuntu" ]; then
    ufw disable >/dev/null 2>&1
    apt-get update
    apt-get remove -y ufw >/dev/null 2>&1
    export DEBIAN_FRONTEND=noninteractive; apt-get install -q -y -o Dpkg::Options::="--force-confdef" -o Dpkg::Options::="--force-confold"  iptables-persistent sshpass rsync
else
    echo "The script does not support this OS, exiting"
    exit 1
fi