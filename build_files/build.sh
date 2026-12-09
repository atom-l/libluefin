#!/bin/bash

set -ouex pipefail

# Copy the contents of system_files/ of the git repo to /
cp -avf "/ctx/system_files"/. /

### Install packages

# Packages can be installed from any enabled yum repo on the image.
# RPMfusion repos are available by default in ublue main images
# List of rpmfusion packages can be found here:
# https://mirrors.rpmfusion.org/mirrorlist?path=free/fedora/updates/43/x86_64/repoview/index.html&protocol=https&redirect=1

# this installs a package from fedora repos
dnf5 -y install tmux
dnf5 -y install jq
dnf5 -y install yq
dnf5 -y install papirus-icon-theme
dnf5 -y install butane

# Use a COPR Example:
#
# dnf5 -y copr enable ublue-os/staging
# dnf5 -y install package
# Disable COPRs so they don't end up enabled on the final image:
# dnf5 -y copr disable ublue-os/staging

#### Example for enabling a System Unit File

systemctl enable podman.socket

#### Myself modifycations

# 将图标主题设置为Papirus
cat <<'EOF' >> /usr/share/glib-2.0/schemas/zz0-bluefin-modifications.gschema.override
# Set default icon theme
[org.gnome.desktop.interface]
icon-theme='Papirus'
EOF

# 替换flathub源
flatpak remote-delete flathub
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak remote-modify flathub --url=https://mirrors.cernet.edu.cn/flathub
flatpak remote-add --title "Fedora Flatpaks" fedora oci+https://registry.fedoraproject.org

# 替换Homebrew源
cat <<'EOF' > /etc/profile.d/homebrew-mirror.sh
export HOMEBREW_BREW_GIT_REMOTE="https://mirrors.tuna.tsinghua.edu.cn/git/homebrew/brew.git"
export HOMEBREW_CORE_GIT_REMOTE="https://mirrors.tuna.tsinghua.edu.cn/git/homebrew/homebrew-core.git"
export HOMEBREW_API_DOMAIN="https://mirrors.tuna.tsinghua.edu.cn/homebrew-bottles/api"
export HOMEBREW_BOTTLE_DOMAIN="https://mirrors.tuna.tsinghua.edu.cn/homebrew-bottles"
export HOMEBREW_INSTALL_FROM_API=1
EOF
chmod 644 /etc/profile.d/homebrew-mirror.sh

# 设置uupd的homebrew代理
uupd_config=/etc/uupd/config.json
uupd_base=$uupd_config
[[ -f $uupd_base ]] || uupd_base=/usr/lib/uupd/config.json
brew_wrapper=/usr/bin/libluefin-brew
test -x "$brew_wrapper"
uupd_tmp=$(mktemp)
jq -e --arg path "$brew_wrapper" '.modules.brew.path = $path' "$uupd_base" > "$uupd_tmp"
install -Dm644 "$uupd_tmp" "$uupd_config"
rm -f "$uupd_tmp"
uupd config-dump | jq -e --arg path "$brew_wrapper" '.modules.brew.path == $path' >/dev/null

# 修改镜像信息
IMAGE_INFO=$(cat /usr/share/ublue-os/image-info.json | jq '
    ."image-name" = "libluefin"
    | ."image-vendor" = "atom-l"
    | ."image-ref" = "ostree-image-signed:docker://ghcr.io/atom-l/libluefin"
    | ."image-tag" = "latest"
    | ."os-category" = "workspace"
')
echo "$IMAGE_INFO" > /usr/share/ublue-os/image-info.json

# 安装k8s相关的管理工具
cat <<EOF >> /etc/yum.repos.d/kubernetes.repo
[kubernetes]
name=Kubernetes
baseurl=https://pkgs.k8s.io/core:/stable:/v1.37/rpm/
enabled=1
gpgcheck=1
gpgkey=https://pkgs.k8s.io/core:/stable:/v1.37/rpm/repodata/repomd.xml.key
exclude=kubelet kubeadm kubectl cri-tools kubernetes-cni
EOF

yum install -y kubeadm kubectl

#启用terra
dnf5 -y install --nogpgcheck --repofrompath 'terra,https://repos.fyralabs.com/terra$releasever' terra-release

#安装Ghosttty
dnf5 -y install ghostty

#安装Yazi
dnf5 -y copr enable lihaohong/yazi
dnf5 -y install yazi

#安装lazygit
dnf5 -y install lazygit

#安装Chezmoi
dnf5 -y install chezmoi

#安装GPaste
dnf5 -y install gpaste
dnf5 -y install gpaste-ui
dnf5 -y install gnome-shell-extension-gpaste
cat <<'EOF' >> /usr/share/glib-2.0/schemas/zz0-bluefin-modifications.gschema.override
[org.gnome.GPaste]
show-history='<Super>v'
launch-ui='<Super><Shift>v'
close-on-select=true
max-history-size=500
images-support=true
EOF
GPASTE_UUID="$(basename "$(find /usr/share/gnome-shell/extensions -maxdepth 1 -iname '*gpaste*' -type d | head -n1)")"
test -n "$GPASTE_UUID"
ZZ0=/usr/share/glib-2.0/schemas/zz0-bluefin-modifications.gschema.override
grep -q "'$GPASTE_UUID'" "$ZZ0" || sed -i "s/^\(enabled-extensions = \[.*\)\][[:space:]]*$/\1, '$GPASTE_UUID']/" "$ZZ0"

#安装resvg
RESVGURL=$(curl -s https://api.github.com/repos/linebender/resvg/releases/latest | jq -r '.assets[] | select(.name | endswith("resvg-linux-x86_64.tar.gz")) | .browser_download_url' | tr -d '\n')
USVGURL=$(curl -s https://api.github.com/repos/linebender/resvg/releases/latest | jq -r '.assets[] | select(.name | endswith("usvg-linux-x86_64.tar.gz")) | .browser_download_url' | tr -d '\n')
curl -L "$RESVGURL" -o /tmp/resvg.tar.gz
curl -L "$USVGURL" -o /tmp/usvg.tar.gz
tar -zxvf /tmp/resvg.tar.gz -C /usr/bin/ && chmod +x /usr/bin/resvg
tar -zxvf /tmp/usvg.tar.gz -C /usr/bin/ && chmod +x /usr/bin/resvg

#删除nano的默认编辑器设置
rm -f /etc/profile.d/nano-default-editor.csh
rm -f /etc/profile.d/nano-default-editor.sh

#编译gnome配置(注意要保持在本文件末尾)
glib-compile-schemas /usr/share/glib-2.0/schemas
