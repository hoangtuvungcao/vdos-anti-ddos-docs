# Tài liệu hướng dẫn vDDoS Proxy Protection

Tổng hợp hướng dẫn triển khai và vận hành vDDoS Proxy Protection từ cơ bản đến nâng cao, dựa trên bộ tài liệu gốc đi kèm.

## 1. Tổng quan dự án

- **Mục tiêu**: Bảo vệ hạ tầng Web/API trước tấn công DDoS Layer 3/4/7 bằng reverse proxy, kết hợp WAF, giới hạn kết nối, cân bằng tải và các lớp bổ trợ.
- **Thành phần chính**:
  1. Hệ thống vDDoS Proxy (Master/Slave, Layer4 Mapping, auto-add, auto-switch).
  2. Bộ kịch bản quản trị (thư mục `Script/` và các script con).
  3. Bộ cấu hình mẫu cho CSF, whitelist bot, geo-block, CDN IP, SSL.
- **Đối tượng**: Quản trị viên Linux, DevOps, đội ngũ SOC, kỹ sư an toàn.
- **Tài nguyên tham khảo**: GitHub của tác giả (`vdstat`, `vDDoS-Layer4-Mapping`, `VDVARNISH`) và các file `.txt` trong thư mục.@`Demo-vDDoS-Modes.txt#1-50`
- **Demo chế độ bảo mật**: thử nghiệm các mức challenge tại `demo-*.vddos.voduy.com` (5s, high, captcha...).@`Demo-vDDoS-Modes.txt#1-13`

### 1.1. Lưu đồ triển khai tổng quát

1. Đánh giá hệ thống hiện tại (tài nguyên, băng thông, tình trạng DDOS).
2. Chuẩn bị server (cài gói phụ thuộc, tối ưu kernel, backup).
3. Cài đặt vDDoS Master → thêm domain → kiểm tra.
4. Bổ sung Slave/HA/Layer4 Mapping theo nhu cầu.
5. Triển khai chính sách bảo mật nâng cao (WAF, whitelist, firewall).
6. Vận hành, giám sát, xử lý sự cố và mở rộng.

## 2. Cấu trúc thư mục tài liệu

| Đường dẫn | Nội dung |
|-----------|----------|
| `*.txt` | Tài liệu hướng dẫn theo chủ đề (cài đặt, SSL, WAF, HA, Layer4...). |
| `Script/Script/` | Script iptables Layer3/4, random cấu hình, update whitelist bot. |
| `Cấu hình CSF anti search IP/` | `install.txt`, `csf.conf`, `csf.allow` mẫu cho firewall backend. |
| `Danh sách đầy đủ Bots Tìm kiếm/` | IP bot tìm kiếm hợp lệ (Google/Bing/Facebook...). |
| `Liên hệ với tôi.txt` | Thông tin tác giả để hỗ trợ nâng cao. |

> **Mẹo**: Khi làm việc với tệp có khoảng trắng hoặc ký tự Unicode, sử dụng dấu nháy kép ví dụ `"TỪNG BƯỚC Tôi sẽ làm gì...txt"` trong lệnh shell.

## 3. Yêu cầu hệ thống & chuẩn bị

1. **Hệ điều hành hỗ trợ**: CentOS/RHEL 6/7/8, AlmaLinux/Rocky, Debian/Ubuntu mới. @`1. Cách cài đặt máy chủ vDDoS Proxy MASTER-SLAVE.txt#5-23`
2. **Người vận hành**: Cần quyền `root`/`sudo`, có thể truy cập console khi gặp sự cố.
3. **Tài nguyên**: CPU/RAM tương ứng lưu lượng đỉnh. Kiểm tra trước khi triển khai:
   ```bash
   htop        # xem CPU/RAM/process
   iptraf-ng   # kiểm tra băng thông
   vdstat      # giám sát kết nối, cổng 80/443
   ```
   Nếu băng thông saturate → cần firewall vật lý/tăng số lượng Slave hoặc kết hợp Cloudflare.@`TỪNG BƯỚC Tôi sẽ làm gì để chống DDOS cho khách hàng của mình.txt#4-63`
4. **Cài đặt gói phụ thuộc**:
   - CentOS/RHEL:
     ```bash
     yum -y install epel-release
     yum -y install wget zip unzip tar curl nano net-tools screen htop iotop iptraf \ 
       gc gcc gcc-c++ automake autoconf make pcre-devel zlib-devel openssl openssl-devel \
       libxml2-devel libxslt-devel gd-devel perl perl-devel perl-ExtUtils-Embed GeoIP-devel \
       gperftools gperftools-devel gnutls-utils sshpass rsync libatomic_ops-devel
     ```
   - Debian/Ubuntu:
     ```bash
     apt update
     apt -y install wget zip unzip tar curl ca-certificates net-tools sshpass rsync \
       build-essential libpcre3 libpcre3-dev zlib1g zlib1g-dev libssl-dev libgd-dev \
       libxml2 libxml2-dev libxslt1-dev uuid-dev libffi-dev libreadline-dev \
       libncursesw5-dev libsqlite3-dev tk-dev
     ```
5. **Tối ưu kernel** (khuyến nghị khi lưu lượng lớn): sao lưu `/etc/sysctl.conf`, áp dụng thông số `nf_conntrack`, `file-max`, `tcp_max_syn_backlog`..., sau đó `sysctl -p` và `reboot`.@`11. Ví dụ cấu hình linux kernel chống ddos.txt#12-117`
6. **Sao lưu & ghi chú**: Snapshot VM/backup cấu hình hiện có (`/vddos`, `/etc/nginx`, DNS records) trước khi thay đổi.
7. **Kiểm tra cổng mở**: Đảm bảo firewall cho phép cổng 80/443 (hoặc cổng custom) trên vDDoS.

## 4. Lộ trình triển khai từ cơ bản đến nâng cao

### 4.1. Bước 1 – Cài đặt vDDoS

1. **Tải và cài đặt mới**:
   ```bash
   cd /root
   wget https://files.voduy.com/vDDoS-Proxy-Protection/latest.sh
   chmod 700 latest.sh
   bash latest.sh
   ```
   - Hệ thống sẽ hỏi lựa chọn: `1. MASTER`, `2. SLAVE`, `3. REMOVE ALL`, `0. Exit`.
   - Chọn đúng vai trò server. Sau cài đặt chạy `vddos restart` để khởi động dịch vụ.@`1. Cách cài đặt máy chủ vDDoS Proxy MASTER-SLAVE.txt#24-48`
2. **Cài đặt thủ công theo phiên bản cụ thể**:
   ```bash
   latest_version=2.3.3
   wget https://files.voduy.com/vDDoS-Proxy-Protection/vddos-$latest_version.tar.gz
   tar xvf vddos-$latest_version.tar.gz
   chmod 700 vddos-$latest_version/*.sh
   cd vddos-$latest_version
   ./install.sh master    # hoặc ./install.sh slave
   ```
3. **Cài đặt lại (giữ cấu hình)**:
   ```bash
   ./install.sh           # chọn 3. REMOVE ALL → tạo /root/vDDoS-BAK-*
   cd vddos-*
   ./install.sh           # cài phiên bản mới nhất
   cd /root/vDDoS-BAK-*
   mv ~/vddos/conf.d/website.conf /vddos/conf.d/
   mv ~/vddos/ssl /vddos/
   mv ~/letsencrypt/* /letsencrypt/
   vddos restart
   ```@`5. Cách cài đặt lại vDDoS Proxy MASTER SERVER.txt#10-47`

> **Ghi chú**: Sau khi cài đặt, kiểm tra tiến trình `ps aux | grep vddos`, xem log `/var/log/vddos/error.log`.

### 4.2. Bước 2 – Thêm website/domain cơ bản

1. **Khai báo thủ công**:
   ```bash
   nano /vddos/conf.d/website.conf
   # Website       Listen            Backend                   Cache Security SSL-Prikey                         SSL-CRTkey
   your-domain.com http://0.0.0.0:80 http://127.0.0.1:8080     no    no       no                                no
   your-domain.com https://0.0.0.0:443 https://127.0.0.1:8443  no    high     /vddos/ssl/your-domain.com.pri    /vddos/ssl/your-domain.com.crt
   ```@`2. Cách Thêm Website-Domain vào vDDoS Proxy.txt#3-10`
2. **Tự động với `vddos-add` (HTTP challenge)**:
   ```bash
   nano /vddos/auto-add/setting.conf
   SSL=auto
   DNS_sleep=66
   Cache=no
   Security=no
   HTTP_Backend=http://BACKEND_IP:80
   HTTPS_Backend=https://BACKEND_IP:443

   vddos-add your-domain.org
   tail -f /vddos/auto-add/log.txt
   vddos reload
   ```@`2. Cách Thêm Website-Domain vào vDDoS Proxy.txt#18-63`
3. **Xin SSL Let's Encrypt qua DNS API**:
   ```bash
   echo 'CF_Key="<GLOBAL_API_KEY>"'  >> /root/.acme.sh/account.conf
   echo 'CF_Email="admin@example.com"' >> /root/.acme.sh/account.conf
   nano /vddos/auto-add/setting.conf   # đặt SSL=dns_cf hoặc dns_he
   vddos-add your-domain.org           # tự động xin *.your-domain.org
   ```
   Nếu thất bại, chạy:
   ```bash
   /usr/bin/vddos-autoadd ssl-again
   ```@`2. Cách Thêm Website-Domain vào vDDoS Proxy.txt#69-176`
4. **Thêm domain thủ công từ control panel**: đảm bảo DNS (A/AAAA) trỏ về IP vDDoS trước, sau đó chạy cron `vddos-autoadd panel vestacp apache` hoặc `vddos-autoadd panel <cp> <backend>` để đồng bộ.@`2. Cách Thêm Website-Domain vào vDDoS Proxy.txt#51-64`
5. **Chuyển hướng & thư mục trắng**: cấu hình trong `domain/<domain>/redirect.conf` và `custom.location.conf` (xem §4.10, §4.11).

Sau mỗi thay đổi: `vddos reload` hoặc `vddos restart` (với cập nhật lớn), kiểm tra `curl -I` và `logs`.

### 4.3. Bước 3 – Kích hoạt chế độ bảo mật

- **Thứ tự chế độ**: `no < 307 < 200 < click < 5s < high < 5s+ < high+ < captcha < captcha+ < hcaptcha`.
- **Thiết lập thủ công**:
  ```bash
  nano /vddos/conf.d/website.conf   # chỉnh cột Security
  vddos reload
  ```
- **Lệnh nhanh `vddos-switch`**:
  ```bash
  vddos-switch your-domain.com high
  vddos-switch allsite hcaptcha
  ```
- **Tự động hóa `vddos-autoswitch`**:
  ```bash
  vddos-autoswitch checkalldomain 5s
  vddos-autoswitch checkdomain your-domain.com high
  ```【@`3. Cách Kích Hoạt Chế Độ Bảo Mật Cho Website Trong vDDoS Proxy.txt#3-36`】
- **Loại bỏ query `?d=1`** khi dùng `5s+`, `high+`, `captcha+`:
  ```bash
  vddos-switch allsite 5s+
  vddos reload; vddos-master synall; vddos-master reloadall
  ```@`6. Cách xóa d=1.txt#3-9`
- **Kết hợp Captcha nâng cao**: `captcha+` (reCAPTCHA v3), `hcaptcha` (khai báo số worker trong `cus/vddos.conf`).@`7. Cách sử dụng hcaptcha - recaptcha v3 & v2.txt#5-30`

### 4.4. Bước 4 – Quản trị SSL

- **Tạo chứng chỉ tự ký mặc định**:
  ```bash
  mkdir -p /vddos/ssl
  openssl req -x509 -nodes -days 3650 -newkey rsa:2048 \
    -keyout /vddos/ssl/your-domain.com.pri \
    -out /vddos/ssl/your-domain.com.crt \
    -subj "/C=US/ST=your-domain.com/L=your-domain.com/O=your-domain.com/OU=vddos/CN=your-domain.com"
  chmod -R 750 /vddos/ssl
  ```@`14. Cách tạo chứng chỉ SSL tự ký mặc định cho vDDoS.txt#1-4`
- **Bảo mật kết nối vDDoS ↔ Backend (Mutual TLS)**:
  ```bash
  nano /vddos/conf.d/domain/your-domain.com/ssl-trusted.conf
  proxy_ssl_name "vDDoS-Trusted";
  proxy_ssl_certificate      /vddos/ssl/trust/your-domain.com/vddos-server.crt;
  proxy_ssl_certificate_key  /vddos/ssl/trust/your-domain.com/vddos.pri;
  proxy_ssl_trusted_certificate /vddos/ssl/trust/your-domain.com/vddos.ca;
  proxy_ssl_verify on;
  proxy_ssl_verify_depth 1;
  proxy_ssl_protocols TLSv1 TLSv1.1 TLSv1.2;
  proxy_ssl_ciphers HIGH:!aNULL:!MD5;
  ```
  Sau đó tải certificate xuống backend và cấu hình Nginx/Apache yêu cầu client certificate.@`8. Cách thêm Chứng chỉ tin cậy (1 chiều và 2 chiều).txt#5-38`

### 4.5. Bước 5 – Giới hạn & ghi log

- **Giới hạn kết nối mỗi IP (toàn hệ thống)**:
  ```bash
  nano /vddos/conf.d/limit-conn.conf
  limit_conn_zone $binary_remote_addr zone=perip:10m;
  limit_conn perip 10;
  limit_conn_status 444;
  limit_req_zone $binary_remote_addr zone=dyn:10m rate=10r/s;
  limit_req zone=dyn burst=10;
  limit_req_status 444;
  vddos restart
  ```@`20. Cách giới hạn kết nối trên mỗi IP.txt#6-19`
- **Giới hạn theo domain**: chỉnh `domain/<domain>/limit-conn.conf` để override (vd. 150 req/s).@`20. Cách giới hạn kết nối trên mỗi IP.txt#25-39`
- **Bật log kiểm tra cookie challenge**:
  ```bash
  nano /vddos/conf.d/logs.conf
  access_log /var/log/vddos/access.log main;
  # log_format main chứa Receivedcookie/Acceptcookie/Correctcookie
  ```
  Đọc log:
  ```bash
  tail -f /var/log/vddos/access.log | grep Correctcookie
  ```@`15. Cách bật log bypass IP hay không.txt#3-25`

### 4.6. Bước 6 – Bảo vệ nâng cao Layer 7

- **Kích hoạt Naxsi WAF**:
  ```bash
  nano /vddos/conf.d/waf.conf
  SecRulesEnabled;
  DeniedUrl "/444.html";
  CheckRule "$SQL >= 8" BLOCK;
  CheckRule "$RFI >= 8" BLOCK;
  # ...
  ```
  Kiểm tra:
  ```bash
  curl -I http://your-domain.com              # 200
  curl -I "http://your-domain.com/?a=%3C"     # 444
  ```@`12. Cách sử dụng tường lửa ứng dụng Web WAF-Block Badbots.txt#9-52`
- **Chặn bad bot / referer** (toàn hệ thống hoặc domain): thêm điều kiện `if ($http_user_agent ~* ...) { return 444; }`.@`12. Cách sử dụng tường lửa ứng dụng Web WAF-Block Badbots.txt#58-75`
- **Whitelist bot tìm kiếm**: cập nhật `/vddos/conf.d/whitelist-botsearch.conf` với danh sách IP (Google, Bing...). Tải danh sách đầy đủ tại `https://link.voduy.com/whitelist-botsearch` hoặc dùng script `Update-Whitelist-IP-Bot-Search.sh`.

> **Tip**: Dùng `whois <ip>` hoặc `dig -x <ip>` để xác minh bot thật trước khi whitelist.

### 4.7. Bước 7 – Master/Slave & đồng bộ

- **Khai báo Slave**:
  ```bash
  nano /vddos/master/slave-ip.conf
  # Name    IP          Username Password Port
  vddos-1   1.1.1.12    root     P@ssw0rd 22
  vddos-2   1.1.1.13    root     P@ssw0rd 22
  ```
- **Đồng bộ cấu hình & reload**:
  ```bash
  vddos reload
  vddos-master synall
  vddos-master reloadall   # hoặc restartall
  tail -f /vddos/master/log.txt
  ```@`4. Cách sử dụng cấu hình đồng bộ MASTER-SLAVE với vDDoS Slave Server.txt#6-26`
- **Gỡ lỗi đồng bộ**: kiểm tra SSH (key/password), port, `sshpass` đã cài, log `/vddos/master/log.txt`.

### 4.8. Bước 8 – Cân bằng tải & khả dụng cao

1. **Cân bằng tải backend**:
   ```bash
   nano /vddos/conf.d/domain/your-domain.com/load-balancing.conf
   upstream backend1-nonssl {
       least_conn;
       server 204.79.197.200:80 max_fails=3 fail_timeout=5s;
       server 107.154.75.41:80 max_fails=3 fail_timeout=5s;
       server 104.20.44.114:80 max_fails=3 fail_timeout=5s;
   }
   upstream backend1-ssl {
       hash $remote_addr$http_user_agent;
       server 204.79.197.200:443 max_fails=3 fail_timeout=5s;
       server 107.154.75.41:443 max_fails=3 fail_timeout=5s;
       server 104.20.44.114:443 max_fails=3 fail_timeout=5s;
   }
   ```@`27. Cách cân bằng tải.txt#16-35`
   Cập nhật `website.conf` dùng `http://backend1-nonssl`, `https://backend1-ssl` → `vddos restart`.
2. **Kiểm tra cân bằng**: dùng công cụ bên ngoài (Dotcom-tools, Site24x7) hoặc `curl` từ nhiều IP để xác minh phân phối request.@`27. Cách cân bằng tải.txt#58-64`
3. **Triển khai High Availability (Keepalived)**:
   - Cài đặt trên cả Master/Slave:
     ```bash
     echo "net.ipv4.ip_nonlocal_bind = 1" >> /etc/sysctl.conf
     sysctl -p
     yum -y install keepalived
     mv /etc/keepalived/keepalived.conf /etc/keepalived/keepalived.conf.bak
     nano /etc/keepalived/keepalived.conf
     ```
   - Cấu hình `vrrp_instance` với VIP `16.11.16.100`, priority khác nhau cho MASTER/SLAVE, script `chk_curl`.
   - Khởi động: `service keepalived start`, `chkconfig keepalived on`.
   - Kiểm tra: tắt dịch vụ trên Master (`service vddos stop`) xem VIP chuyển sang Slave.@`28. Làm thế nào để có tính khả dụng cao.txt#14-153`

### 4.9. Bước 9 – Layer 4 Mapping & Firewall

- **Layer4 Mapping**:
  ```bash
  curl -L https://github.com/duy13/vDDoS-Layer4-Mapping/raw/master/vddos-layer4-mapping -o /usr/bin/vddos-layer4
  chmod 700 /usr/bin/vddos-layer4
  vddos-layer4
  ```
  - Chọn chế độ Cloud (Captcha All Country, Monitor & Captcha, Monitor & Block, Remove rule) hoặc CSF.
  - Nhập email/API Key/Zone ID Cloudflare khi được yêu cầu.
  - Theo dõi log Cloudflare/CSF sau khi kích hoạt.@`29. Cách sử dụng vDDoS Layer4 Mapping.txt#4-111`
- **Firewall khẩn cấp Layer3/4** (`blockall.sh`):
  ```bash
  cd Script/Script/Deny_All_Layer3_4
  nano whitelist.txt                 # thêm IP cần cho phép
  bash blockall.sh                   # reset iptables → chỉ cho phép whitelist + SSH
  ```
  Khôi phục iptables: `bash flushall.sh`.@`Script/Script/Deny_All_Layer3_4/blockall.sh#3-28`
- **CSF trên backend**:
  ```bash
  cd /usr/src
  wget https://download.configserver.com/csf.tgz
  tar -xvf csf.tgz && cd csf && sh install.sh
  sed -i 's/TESTING = "1"/TESTING = "0"/' /etc/csf/csf.conf
  nano /etc/csf/csf.conf            # xóa 80/443 khỏi TCP_IN
  nano /etc/csf/csf.allow           # thêm IP Cloudflare/Sucuri/vDDoS
  /usr/sbin/csf -tf && /usr/sbin/csf -df && /usr/sbin/csf -r && /usr/sbin/csf -q
  service lfd restart
  ```@`17. Cách dùng CSF chặn tất cả kết nối trực tiếp đến backend.txt#10-54`

### 4.10. Bước 10 – Tích hợp & mở rộng

- **Proxy TCP/UDP (ví dụ DNS 53)**:
  ```bash
  nano /vddos/conf.d/tcp-udp-proxy.conf
  stream {
      server_traffic_status_zone;
      geoip_country /usr/share/GeoIP/GeoIP.dat;
      limit_conn_zone $binary_remote_addr zone=ip_addr:10m;

      upstream backend_dns {
          hash $remote_addr consistent;
          server 8.8.8.8:53 max_fails=3 fail_timeout=5s;
          server 8.8.4.4:53 max_fails=3 fail_timeout=5s;
      }

      server {
          listen 0.0.0.0:53;
          limit_conn ip_addr 1;
          proxy_download_rate 100k;
          proxy_upload_rate 100k;
          proxy_pass backend_dns;
      }

      server {
          listen 0.0.0.0:53 udp;
          limit_conn ip_addr 1;
          proxy_download_rate 100k;
          proxy_upload_rate 100k;
          proxy_pass backend_dns;
      }
  }
  ```
  Giám sát: `cat /vddos/UpShield_Monitor.txt`.@`10. Cách sử dụng hỗ trợ proxy tcp-udp.txt#5-48`
- **WebSocket (WSS)**:
  ```bash
  nano /vddos/conf.d/domain/your-domain.com/wss.conf
  proxy_http_version 1.1;
  proxy_set_header Upgrade $http_upgrade;
  proxy_set_header Connection "upgrade";
  proxy_read_timeout 86400;
  ```@`9. Cách sử dụng hỗ trợ Wss.txt#3-10`
- **Tích hợp Varnish & HTTPS**:
  ```bash
  nano /vddos/conf.d/website.conf      # listen HTTP 83 → proxy HTTPS 8443
  sed -i "s#8080#83#g" /etc/varnish/default.vcl
  sed -i "s#4.9.1.19#127.0.0.1#g" /etc/varnish/default.vcl
  service varnish restart

  # Wordpress ghi nhận IP thật
  nano /home/<user>/web/your-domain.com/public_html/wp-config.php
  if ( isset( $_SERVER['HTTP_X_FORWARDED_FOR'] ) ) {
      $http_x_headers = explode(',', $_SERVER['HTTP_X_FORWARDED_FOR']);
      $_SERVER['REMOTE_ADDR'] = $http_x_headers[0];
  }
  ```@`18. Cách sử dụng HTTPS-vDDOS-Varnish.txt#3-51`
- **Reuseport giảm CPU**: mở file `31. Cách sử dụng Reuseport để giảm mức sử dụng CPU.txt` và thực thi hướng dẫn (bật `reuseport` trong `vddos.conf`).
- **Random cấu hình challenge**:
  ```bash
  cd Script/Script
  bash random-vddos.conf.sh
  ```
- **Chỉnh Server Header** (tùy biến brand): tải source, sửa `src/http/ngx_http_header_filter_module.c`, cài lại bằng `./install.sh`.@`13. Cách chỉnh sửa Server header.txt#6-44`
- **Redirect HTTP → HTTPS, WWW → non-WWW**:
  ```bash
  nano /vddos/conf.d/domain/your-domain.com/redirect.conf
  set $schemedomain "${scheme}://${host}";
  if ($schemedomain = "http://your-domain.com") {
      return 301 https://your-domain.com$request_uri;
  }
  if ($schemedomain = "http://www.your-domain.com") {
      return 301 http://your-domain.com$request_uri;
  }
  ```
  Có thể thêm rule chuyển hướng giữa các miền nếu cần, sau đó `vddos restart`.@`26. Cách chuyển hướng HTTP sang HTTPS Chuyển hướng WWW sang NON-WWW.txt#4-34`

### 4.11. Quản lý whitelist/blacklist nâng cao

1. **Thêm IP Proxy/CDN (Cloudflare, Sucuri...)**:
   ```bash
   nano /vddos/conf.d/cdn-ip.conf
   set_real_ip_from 173.245.48.0/20;
   # ... (danh sách đầy đủ Cloudflare, Incapsula, Google)
   real_ip_header X-Forwarded-For;
   ```@`21. Cách Thêm IP PROXY - IP CDN Server Cloudflare-Sucuri-Incapsula-Google.txt#5-85`
2. **Chặn quốc gia/IP**:
   ```bash
   nano /vddos/conf.d/blacklist-countrycode.conf
   geoip_country /usr/share/GeoIP/GeoIP.dat;
   map $geoip_country_code $allowed_country {
       default yes;
       TK no;    # chặn Tokelau
   }
   deny 10.9.8.7;
   ```
   Có thể đặt riêng cho từng domain trong `domain/<domain>/blacklist-countrycode.conf`.@`19. Cách chặn IP quốc gia.txt#3-38`
3. **Whitelist URL query string**:
   ```bash
   nano /vddos/conf.d/domain/your-domain.com/custom.location.conf
   if ($args ~ "id=start&do=index") { testcookie off; }
   ```@`23. Cách lập Danh sách trắng cho chuỗi truy vấn URL.txt#5-12`
4. **Whitelist User-Agent**:
   ```bash
   nano /vddos/conf.d/domain/your-domain.com/whitelist-useragent.conf
   if ($http_user_agent = "thisissecret") { testcookie off; }
   ```@`24. Cách lập Danh sách trắng cho Client User-Agent.txt#3-10`
5. **Whitelist thư mục / reverse proxy nội bộ**:
   ```bash
   nano /vddos/conf.d/domain/your-domain.com/redirect.conf
   set $schemedomain "${scheme}://${host}";
   location /secret/folder {
       proxy_set_header Host $host;
       proxy_set_header X-Real-IP $remote_addr;
       proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
       proxy_pass http://72.13.44.113:80;
   }
   ```@`25. Cách đưa danh sách trắng vào danh sách miền của bạn.txt#4-14`
6. **Thay đổi cổng mặc định của backend (aaPanel/BT panel)**:
   ```bash
   cp -r /www/server/panel/vhost/nginx /www/server/panel/vhost/nginx.bak
   sed -i "s#80;#88;#g" /www/server/panel/vhost/nginx/*.conf
   sed -i "s#443#999#g" /www/server/panel/vhost/nginx/*.conf
   service nginx restart
   netstat -lntup | grep nginx
   ```@`Tài liệu riêng.txt#3-20`

7. **Tích hợp Varnish nhiều tầng**:
   ```bash
   curl -L https://github.com/duy13/VDVARNISH/raw/master/vdvarnish.sh -o vdvarnish.sh
   bash vdvarnish.sh          # cấu hình port 82 -> 83 -> backend 8443
   nano /vddos/conf.d/website.conf
   # Lắng nghe HTTPS 443 -> HTTP 82 -> HTTP 83 -> HTTPS 8443 theo mô hình 4 bước
   vddos reload
   ```
   Điều chỉnh `wp-config.php` hoặc ứng dụng để nhận `X-Forwarded-Proto`.

## 5. Quy trình vận hành & giám sát

1. **Kiểm tra nhanh**:
   ```bash
   vddos status
   tail -f /var/log/vddos/error.log
   tail -f /var/log/vddos/access.log | grep -i denied
   vdstat
   ```
2. **Kịch bản khi bị tấn công**:
   1. Xác minh băng thông (`iptraf`, `ifstat`). Nếu overload, bổ sung Cloudflare / thêm Slave.
   2. Tăng chế độ bảo mật: `vddos-switch allsite high+`, `captcha+`, `hcaptcha`.
   3. Kích hoạt Layer4 Mapping (Captcha-All-Country) hoặc CSF block.
   4. Thực thi `blockall.sh` nếu cần đóng toàn bộ kết nối Layer3/4 khẩn cấp.
   5. Theo dõi log cookie để phát hiện bypass → điều chỉnh whitelist.
3. **Thu thập chứng cứ**: lưu log access/error, `vdstat`, `iptraf` để báo cáo cho khách hàng.
4. **Kiểm thử định kỳ**: dùng `curl`, `ab`, `wrk` để kiểm tra response trong các chế độ challenge.

## 6. Xử lý sự cố tiêu biểu

| Sự cố | Hướng xử lý |
|-------|-------------|
| Lỗi 520 trên Cloudflare khi dùng vDDoS | Sửa cấu hình Apache/DirectAdmin/aaPanel: ưu tiên `Protocols http/1.1 h2`, khởi động lại Apache.@`16. Cách sửa lỗi 520 CloudFlare khi sử dụng vDDoS proxy cho Apache của Directadmin-aaPanel-etcs....txt#7-31` |
| Backend nhận sai IP | Đảm bảo đã cấu hình `X-Forwarded-For` và điều chỉnh ứng dụng (ví dụ Wordpress).@`18. Cách sử dụng HTTPS-vDDOS-Varnish.txt#17-28`
| Không lấy được SSL Let's Encrypt | Xóa cấu hình cũ, đảm bảo DNS trỏ về đúng IP trước khi chạy `vddos-autoadd`, thử `ssl-again` nếu cần.@`2. Cách Thêm Website-Domain vào vDDoS Proxy.txt#51-176`
| Bypass challenge | Bật log cookie, tăng chế độ bảo mật, kiểm tra whitelist.

## 7. Tham khảo script & tiện ích

- `Script/Script/Deny_All_Layer3_4/`: Tự động hóa iptables cho tình huống khẩn cấp.
- `Script/Script/Update-Whitelist-IP-Bot-Search.sh`: Đồng bộ whitelist bot.
- `Script/Script/random-vddos.conf.sh`: Random hóa cấu hình thử thách.
- `Cấu hình CSF anti search IP/`: Cài đặt CSF nâng cao (`install.txt`, `csf.conf`).
- `Script/Script/whitelist.txt`: Danh sách IP cần giữ khi áp dụng `blockall.sh`.
- `Script.zip`, `Danh sách đầy đủ Bots Tìm kiếm.zip`: phiên bản nén để sao lưu dễ dàng.
- `Script/Script/Deny_All_Layer3_4/install_iptables.sh`: Cài iptables-services (CentOS) hoặc iptables-persistent (Debian) sau khi tắt firewalld/ufw. Chạy script trước `blockall.sh` nếu máy chủ dùng firewalld.@`Script/Script/Deny_All_Layer3_4/install_iptables.sh#3-54`
- `Script/Script/Deny_All_Layer3_4/flushall.sh`: Khôi phục iptables về trạng thái mở sau khi dùng `blockall.sh`.@`Script/Script/Deny_All_Layer3_4/flushall.sh#3-24`
- `Script/Script/Update-Whitelist-IP-Bot-Search.sh`: Cập nhật whitelist bot và cơ sở dữ liệu GeoIP, sau đó `vddos restart`.

## 8. Liên hệ hỗ trợ

- Sử dụng file `Liên hệ với tôi.txt` để lấy thông tin tác giả. Khi tất cả giải pháp thất bại, có thể chuyển DNS sang `tess.ns.cloudflare.com` và `alec.ns.cloudflare.com`, sau đó liên hệ Telegram `Deew17` để được hỗ trợ khẩn.@`Liên hệ với tôi.txt#2-9`
- Kết hợp tài liệu gốc tại GitHub dự án (vdstat, vDDoS Layer4 Mapping, VDVARNISH) để cập nhật tính năng mới.
- Theo dõi nhóm Google đã cung cấp trong `Tài liệu riêng.txt` để nhận thông báo thay đổi cấu hình.@`Tài liệu riêng.txt#1-20`

---

> **Khuyến nghị**: Sau mỗi thay đổi cấu hình, luôn kiểm thử bằng công cụ bên ngoài (Dotcom-tools, Site24x7) để đảm bảo cân bằng tải, SSL, challenge hoạt động ổn định.@`27. Cách cân bằng tải.txt#58-64`

---

**Checklist nhanh sau triển khai**

1. `vddos status` hiển thị `running`.
2. `curl -I http://domain` trả 200, `curl -I "http://domain/?a=%3C"` trả 444 (khi bật WAF).
3. SSL hợp lệ (`openssl s_client -connect domain:443 -servername domain`).
4. Master và Slave đồng bộ không lỗi (`tail -n 20 /vddos/master/log.txt`).
5. Đã backup cấu hình quan trọng (`/vddos/conf.d`, `/vddos/ssl`, `/etc/keepalived`).
