#!/bin/bash
# echo '*/25 * * * * root bash /root/random-vddos.conf.sh' >> /etc/crontab
randomcookie_name=`cat /dev/urandom | tr -cd 'a-zA-Z0-9' | head -c 4`
randomcookie_secret=`cat /dev/urandom | tr -cd 'a-zA-Z0-9' | head -c 4`
deletelich='cookie_'
sed -i "s/.*$deletelich.*//" /vddos/conf.d/cus/vddos.conf  >/dev/null 2>&1
echo '
cookie_name: '$randomcookie_name' #Sets cookie name (Option: string)
cookie_secret: '$randomcookie_secret' #Sets cookie secret key (Option: random string)' >> /vddos/conf.d/cus/vddos.conf

/usr/bin/vddos reload
vddos_conf=`cat /vddos/conf.d/cus/vddos.conf | awk 'NF'`
echo "$vddos_conf" > /vddos/conf.d/cus/vddos.conf
cat /vddos/conf.d/cus/vddos.conf