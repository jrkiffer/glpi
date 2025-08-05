#!/bin/bash

# Instalador Automático do GLPI em Ubuntu 22.04
# Atenção: NÃO USE EM PRODUÇÃO SEM REVISAR A SENHA DO BANCO E CONFIGURAÇÕES DE SEGURANÇA

set -e

echo "Atualizando o sistema..."
sudo apt update
sudo apt dist-upgrade -y

echo "Configurando timezone..."
sudo timedatectl set-timezone America/Sao_Paulo

echo "Instalando pacotes necessários..."
sudo apt install -y nginx mariadb-server mariadb-client php-fpm php-dom php-fileinfo php-json php-simplexml php-xmlreader php-xmlwriter php-curl php-gd php-intl php-mysqli php-bz2 php-zip php-exif php-ldap php-opcache php-mbstring wget tar unzip

echo "Criando banco de dados GLPI..."
sudo mysql -e "CREATE DATABASE glpi"
sudo mysql -e "GRANT ALL PRIVILEGES ON glpi.* TO 'glpi'@'localhost' IDENTIFIED BY '1cd73cddc8dad1fef981391f'"
sudo mysql -e "GRANT SELECT ON mysql.time_zone_name TO 'glpi'@'localhost'"
sudo mysql -e "FLUSH PRIVILEGES"

echo "Carregando timezones no MySQL..."
mysql_tzinfo_to_sql /usr/share/zoneinfo | sudo mysql -u root mysql

echo "Ajustando configurações do PHP..."
sudo sed -i 's/^session.cookie_httponly =/session.cookie_httponly = on/' /etc/php/8.1/fpm/php.ini
sudo sed -i 's/^;date.timezone =/date.timezone = America\/Sao_Paulo/' /etc/php/8.1/fpm/php.ini

echo "Criando configuração do Nginx..."
cat << "EOF" | sudo tee /etc/nginx/nginx.conf > /dev/null
user www-data;
worker_processes auto;
pid /run/nginx.pid;
include /etc/nginx/modules-enabled/*.conf;
events {
        worker_connections 768;
}
http {
        sendfile on;
        tcp_nopush on;
        include /etc/nginx/mime.types;
        default_type application/octet-stream;
        access_log /var/log/nginx/access.log;
        error_log /var/log/nginx/error.log;
        gzip on;
        gzip_types text/plain text/css application/json application/javascript text/xml application/xml application/xml+rss text/javascript;

        server {
            listen 80;
            server_name _;
            root /var/www/glpi/public;
            index index.php;
            location / {
                try_files \$uri /index.php\$is_args\$args;
            }
            location ~ ^/index\.php\$ {
                fastcgi_split_path_info ^(.+\.php)(/.+)\$;
                fastcgi_pass unix:/run/php/php8.1-fpm.sock;
                fastcgi_index index.php;
                include /etc/nginx/fastcgi.conf;
            }
        }
}
EOF

echo "Reiniciando serviços..."
sudo systemctl restart nginx php8.1-fpm mysql

echo "Baixando GLPI..."
wget https://github.com/glpi-project/glpi/releases/download/10.0.15/glpi-10.0.15.tgz
tar -zxf glpi-10.0.15.tgz
sudo mv glpi /var/www/glpi
sudo chown -R www-data:www-data /var/www/glpi/

echo "Instalando GLPI pela CLI..."
sudo php /var/www/glpi/bin/console db:install     --default-language=pt_BR     --db-host=localhost     --db-port=3306     --db-name=glpi     --db-user=glpi     --db-password=1cd73cddc8dad1fef981391f     --no-interaction

echo "Removendo instalador web..."
sudo rm /var/www/glpi/install/install.php

echo "Movendo arquivos sensíveis..."
sudo mv /var/www/glpi/files /var/lib/glpi
sudo mv /var/www/glpi/config /etc/glpi
sudo mkdir /var/log/glpi
sudo chown -R www-data:www-data /var/log/glpi

echo "Criando downstream.php..."
cat << "EOF" | sudo tee /var/www/glpi/inc/downstream.php > /dev/null
<?php
define('GLPI_CONFIG_DIR', '/etc/glpi/');
if (file_exists(GLPI_CONFIG_DIR . '/local_define.php')) {
   require_once GLPI_CONFIG_DIR . '/local_define.php';
}
EOF

echo "Criando local_define.php..."
cat << "EOF" | sudo tee /etc/glpi/local_define.php > /dev/null
<?php
define('GLPI_VAR_DIR', '/var/lib/glpi');
define('GLPI_LOG_DIR', '/var/log/glpi');
EOF

echo "Instalação do GLPI concluída! Acesse via navegador e finalize a configuração."
