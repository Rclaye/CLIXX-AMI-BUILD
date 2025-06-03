#!/bin/bash
set -x

# Update system
sudo yum update -y

# Install necessary dependencies for Clixx application
sudo yum install -y httpd mariadb-server php php-mysqlnd git nfs-utils
sudo amazon-linux-extras install -y lamp-mariadb10.2-php7.2 php7.2
sudo yum install -y php-mbstring php-xml php-gd php-curl

# Install AWS Inspector Agent
curl -O https://inspector-agent.amazonaws.com/linux/latest/install
sudo bash install

# Install WordPress CLI
cd /tmp
curl -O https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar
chmod +x wp-cli.phar
sudo mv wp-cli.phar /usr/local/bin/wp

# Set up Apache
sudo systemctl enable httpd
sudo systemctl enable mariadb

# Create application directories
sudo mkdir -p /var/www/html
sudo chown -R apache:apache /var/www/html
sudo chmod -R 755 /var/www/html

# Install AWS CLI v2
curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip"
unzip awscliv2.zip
sudo ./aws/install

# Set up LVM tools for EBS volume management
sudo yum install -y lvm2

# Configure Apache for WordPress
sudo sed -i 's/AllowOverride None/AllowOverride All/g' /etc/httpd/conf/httpd.conf

echo "Clixx AMI setup completed successfully"
