#!/bin/bash

# DevEnv+Multi-WordPress Installer
# Version 3.0
# Description: Cài đặt môi trường dev + nhiều dự án WordPress với database online

echo "🔧 Bắt đầu quá trình cài đặt môi trường phát triển..."

# Kiểm tra quyền root
if [ "$EUID" -ne 0 ]; then
  echo "❌ Vui lòng chạy script với quyền root (sudo)"
  exit 1
fi

# Hàm kiểm tra và cài gói
install_if_missing() {
    local pkg=$1
    if ! dpkg -l | grep -q "^ii  $pkg "; then
        echo "⬇️ Đang cài đặt: $pkg"
        apt install -y "$pkg"
    else
        echo "✅ $pkg đã được cài đặt"
    fi
}

# Cập nhật hệ thống
echo "🔄 Cập nhật hệ thống..."
apt update && apt upgrade -y

# Cài các công cụ cơ bản
echo "📦 Cài đặt các công cụ cơ bản..."
base_packages=(
    curl wget gnupg2 lsb-release software-properties-common 
    unzip zip build-essential libssl-dev zlib1g-dev 
    libbz2-dev libreadline-dev libsqlite3-dev llvm 
    libncursesw5-dev xz-utils tk-dev libxml2-dev 
    libxmlsec1-dev libffi-dev liblzma-dev ca-certificates
)

for pkg in "${base_packages[@]}"; do
    install_if_missing "$pkg"
done

# --- PHP & Composer ---
echo "📦 Đang cài đặt PHP 8.3 và Composer..."

# Kiểm tra repo ondrej/php
if ! grep -q "ondrej/php" /etc/apt/sources.list.d/*; then
    echo "➕ Thêm repo ondrej/php"
    add-apt-repository ppa:ondrej/php -y
    apt update
fi

php_packages=(
    php8.3 php8.3-cli php8.3-common php8.3-mbstring 
    php8.3-xml php8.3-curl php8.3-mysql php8.3-bcmath 
    php8.3-zip php8.3-gd php8.3-intl php8.3-soap 
    php8.3-readline php8.3-pgsql php8.3-sqlite3 
    php8.3-imap php8.3-opcache php8.3-xdebug php8.3-dev
    apache2 libapache2-mod-php8.3
)

for pkg in "${php_packages[@]}"; do
    install_if_missing "$pkg"
done

update-alternatives --set php /usr/bin/php8.3

# Cài Composer nếu chưa có
if ! command -v composer &> /dev/null; then
    echo "📦 Cài Composer..."
    EXPECTED_CHECKSUM="$(php -r 'copy("https://composer.github.io/installer.sig", "php://stdout");')"
    php -r "copy('https://getcomposer.org/installer', 'composer-setup.php');"
    ACTUAL_CHECKSUM="$(php -r "echo hash_file('sha384', 'composer-setup.php');")"
    
    if [ "$EXPECTED_CHECKSUM" != "$ACTUAL_CHECKSUM" ]; then
        echo '❌ Composer installer checksum không hợp lệ'
        rm composer-setup.php
        exit 1
    fi
    
    php composer-setup.php --install-dir=/usr/local/bin --filename=composer
    rm composer-setup.php
else
    echo "✅ Composer đã tồn tại."
fi

# --- Laravel Installer ---
echo "🚀 Cài đặt Laravel Installer..."

# Cài đặt Laravel global
su - "$SUDO_USER" -c "composer global require laravel/installer"

# Lấy đường dẫn bin Laravel
LARAVEL_BIN_PATH=$(su - "$SUDO_USER" -c 'composer global config bin-dir --absolute 2>/dev/null' | head -1)

if [ -n "$LARAVEL_BIN_PATH" ]; then
    # Thêm vào PATH nếu chưa có
    if ! grep -q "$LARAVEL_BIN_PATH" /home/"$SUDO_USER"/.bashrc; then
        echo "export PATH=\"$LARAVEL_BIN_PATH:\$PATH\"" >> /home/"$SUDO_USER"/.bashrc
    fi
    if [ -f /home/"$SUDO_USER"/.zshrc ] && ! grep -q "$LARAVEL_BIN_PATH" /home/"$SUDO_USER"/.zshrc; then
        echo "export PATH=\"$LARAVEL_BIN_PATH:\$PATH\"" >> /home/"$SUDO_USER"/.zshrc
    fi
    echo "✅ Laravel đã được thêm vào PATH cho user: $SUDO_USER"
else
    echo "⚠️ Không tìm thấy đường dẫn Laravel, bỏ qua cấu hình PATH"
fi

echo "👉 Bạn cần mở terminal mới hoặc chạy: source ~/.bashrc"

# --- Node.js ---
echo "📦 Đang kiểm tra Node.js..."
if ! command -v node &> /dev/null; then
    echo "📦 Đang cài đặt Node.js LTS..."
    curl -fsSL https://deb.nodesource.com/setup_lts.x | bash -
    apt install -y nodejs
    
    # Cài Yarn
    npm install --global yarn
else
    echo "✅ Node.js đã được cài đặt."
fi

# --- Python 3.12 ---
echo "🐍 Cài đặt Python 3.12 và pip..."

# Kiểm tra repo deadsnakes
if ! grep -q "deadsnakes/ppa" /etc/apt/sources.list.d/*; then
    add-apt-repository ppa:deadsnakes/ppa -y
    apt update
fi

python_packages=(
    python3.12 python3.12-venv python3.12-dev python3-distutils
)

for pkg in "${python_packages[@]}"; do
    install_if_missing "$pkg"
done

update-alternatives --install /usr/bin/python python /usr/bin/python3.12 1
update-alternatives --install /usr/bin/pip pip /usr/bin/pip3 1

# Cài pip cho Python 3.12 nếu chưa có
if ! python3.12 -m pip &> /dev/null; then
    curl -sS https://bootstrap.pypa.io/get-pip.py | python3.12
fi

pip install virtualenv

# --- Git & SSH ---
echo "🔐 Cài đặt Git và thiết lập SSH..."

install_if_missing git

read -p "📝 Nhập tên Git (user.name): " git_username
read -p "📧 Nhập email Git (user.email): " git_email

git config --global user.name "$git_username"
git config --global user.email "$git_email"
git config --global core.editor "nano"

echo "✅ Đã cấu hình Git:"
git config --global --list

# Tạo SSH key nếu chưa có
if [ ! -f /home/"$SUDO_USER"/.ssh/id_rsa.pub ]; then
    echo "🔐 Chưa có SSH key, đang tạo mới..."
    sudo -u "$SUDO_USER" ssh-keygen -t rsa -b 4096 -C "$git_email" -N "" -f /home/"$SUDO_USER"/.ssh/id_rsa
else
    echo "🔐 SSH key đã tồn tại."
fi

eval "$(ssh-agent -s)"
ssh-add /home/"$SUDO_USER"/.ssh/id_rsa

echo ""
echo "👉 SSH public key của bạn (dán vào GitHub):"
cat /home/"$SUDO_USER"/.ssh/id_rsa.pub
echo ""
echo "🔗 Thêm SSH key vào GitHub: https://github.com/settings/keys"
echo ""
echo "📌 Kiểm tra kết nối GitHub sau khi thêm key:"
echo "    ssh -T git@github.com"

# --- Kiểm tra lại ---
echo ""
echo "✅ Phiên bản đã cài:"
php -v
composer -V
su - "$SUDO_USER" -c "laravel --version" 2>/dev/null || echo "⚠️ Không tìm thấy lệnh laravel"
node -v
npm -v
python --version
pip --version
git --version

# --- Phần WordPress với DB Online ---
echo ""
read -p "❓ Bạn có muốn cài đặt dự án WordPress? (y/n) " install_wp
if [[ ! "$install_wp" =~ ^[Yy]$ ]]; then
    echo "⏩ Bỏ qua cài đặt WordPress."
    echo ""
    echo "🎉 Xong rồi fen ơi! Môi trường dev đã sẵn sàng để triển chiến."
    exit 0
fi

# Bật module Apache cần thiết
a2enmod rewrite
systemctl restart apache2

# Tạo thư mục projects nếu chưa có
PROJECTS_DIR="/var/www/projects"
mkdir -p "$PROJECTS_DIR"
chown -R "$SUDO_USER":www-data "$PROJECTS_DIR"
chmod -R 775 "$PROJECTS_DIR"

# Hàm cài đặt 1 dự án WordPress
install_wordpress_project() {
    local project_id=$1
    
    echo ""
    echo "📝 Dự án WordPress #$project_id:"
    read -p "→ Tên dự án (vd: my_shop, blog_congty): " project_name
    read -p "→ Domain (vd: project$project_id.local): " domain
    read -p "→ Tên database online: " dbname
    read -p "→ Username database: " dbuser
    read -p "→ Password database: " dbpass
    read -p "→ Host database (IP/Domain:Port): " dbhost
    
    # Tạo thư mục dự án
    PROJECT_PATH="$PROJECTS_DIR/$project_name"
    mkdir -p "$PROJECT_PATH"
    
    # Tải và giải nén WordPress
    echo "📦 Tải WordPress cho $project_name..."
    cd /tmp
    wget -q https://wordpress.org/latest.tar.gz
    tar -xzf latest.tar.gz
    mv wordpress/* "$PROJECT_PATH"
    rm -r wordpress latest.tar.gz
    
    # Cấu hình quyền
    chown -R www-data:www-data "$PROJECT_PATH"
    find "$PROJECT_PATH" -type d -exec chmod 755 {} \;
    find "$PROJECT_PATH" -type f -exec chmod 644 {} \;
    
    # Tạo file cấu hình
    echo "⚙️ Tạo file cấu hình wp-config.php..."
    cat > "$PROJECT_PATH/wp-config.php" <<EOL
<?php
define( 'DB_NAME', '$dbname' );
define( 'DB_USER', '$dbuser' );
define( 'DB_PASSWORD', '$dbpass' );
define( 'DB_HOST', '$dbhost' );
define( 'DB_CHARSET', 'utf8mb4' );
define( 'DB_COLLATE', '' );

define( 'AUTH_KEY',         '$(openssl rand -base64 48)' );
define( 'SECURE_AUTH_KEY',  '$(openssl rand -base64 48)' );
define( 'LOGGED_IN_KEY',    '$(openssl rand -base64 48)' );
define( 'NONCE_KEY',        '$(openssl rand -base64 48)' );
define( 'AUTH_SALT',        '$(openssl rand -base64 48)' );
define( 'SECURE_AUTH_SALT', '$(openssl rand -base64 48)' );
define( 'LOGGED_IN_SALT',   '$(openssl rand -base64 48)' );
define( 'NONCE_SALT',       '$(openssl rand -base64 48)' );

\$table_prefix = 'wp_${project_name}_';

define( 'WP_DEBUG', true );
define( 'WP_HOME', 'http://$domain' );
define( 'WP_SITEURL', 'http://$domain' );

if ( ! defined( 'ABSPATH' ) ) {
    define( 'ABSPATH', __DIR__ . '/' );
}
require_once ABSPATH . 'wp-settings.php';
EOL

    # Cấu hình Apache
    echo "🌐 Thiết lập virtual host cho $domain..."
    cat > "/etc/apache2/sites-available/$project_name.conf" <<EOF
<VirtualHost *:80>
    ServerAdmin admin@$domain
    DocumentRoot $PROJECT_PATH
    ServerName $domain
    
    <Directory $PROJECT_PATH>
        Options FollowSymLinks
        AllowOverride All
        Require all granted
    </Directory>
    
    ErrorLog \${APACHE_LOG_DIR}/$project_name-error.log
    CustomLog \${APACHE_LOG_DIR}/$project_name-access.log combined
</VirtualHost>
EOF

    # Kích hoạt site
    a2ensite "$project_name.conf"
    
    # Cấu hình hosts nếu là domain local
    if [[ $domain == *".local"* ]]; then
        echo "127.0.0.1 $domain" >> /etc/hosts
    fi

    # Kiểm tra kết nối database
    echo "🔍 Kiểm tra kết nối database..."
    if command -v mysql &> /dev/null; then
        mysql -h "$dbhost" -u "$dbuser" -p"$dbpass" -e "SHOW DATABASES;" 2>/dev/null | grep -q "$dbname"
        if [ $? -eq 0 ]; then
            echo "✅ Kết nối database thành công!"
        else
            echo "⚠️ Không thể kết nối đến database. Vui lòng kiểm tra:"
            echo "   - Thông tin kết nối"
            echo "   - Quyền truy cập từ IP này"
            echo "   - Tường lửa database server"
        fi
    fi
    
    echo "✅ Đã cài đặt dự án $project_name tại: http://$domain"
}

# Hỏi số lượng dự án
read -p "🔢 Bạn muốn cài bao nhiêu dự án WordPress? " num_projects

# Cài đặt từng dự án
for ((i=1; i<=num_projects; i++))
do
    install_wordpress_project $i
done

# Khởi động lại Apache
systemctl restart apache2

# Tạo shortcut quản lý dự án
cat > /usr/local/bin/manage-projects <<'EOL'
#!/bin/bash
echo "📂 Danh sách dự án:"
ls /var/www/projects
EOL

chmod +x /usr/local/bin/manage-projects

# Hoàn tất
echo ""
echo "🎉 Đã cài đặt thành công $num_projects dự án WordPress!"
echo "👉 Quản lý dự án:"
echo "   - Thư mục dự án: /var/www/projects"
echo "   - Lệnh xem dự án: manage-projects"
echo ""
echo "🔧 Cấu hình Apache:"
echo "   - File cấu hình: /etc/apache2/sites-available/"
echo "   - Logs: /var/log/apache2/project-*-error.log"
echo ""
echo "🎉 Xong rồi fen ơi! Môi trường dev + $num_projects dự án WordPress đã sẵn sàng để triển chiến."
