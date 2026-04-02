# Statping-ng Windows 编译部署指南

## 概述

本仓库的前端和后端不是分开部署的：
- 前端：`frontend/` 下的 Vue 2 应用
- 后端：`cmd/` 下的 Go 应用
- 最终产物：一个 Go 二进制文件，同时提供 API 服务和内置的前端资源

生产构建流程：
1. 构建前端到 `frontend/dist`
2. 复制前端输出到 `source/dist`
3. 在 `source/` 目录运行 `rice embed-go` 将资源嵌入 Go 代码
4. 编译 Go 二进制文件

Windows 打包目标平台：`windows/amd64`

## 仓库构建注意事项

- `frontend/package.json` 使用了 `rm -rf`，所以原生的 `cmd.exe`/PowerShell 不适合运行前端构建
- 推荐使用以下环境进行打包：
  - macOS 或 Linux
  - WSL
  - Git Bash / MSYS2
  - CI  runner
- 仓库目前使用较旧版本的 Node 工具链
  - `Makefile` 指定 `NODE_VERSION=16.14.0`
  - `Dockerfile` 也使用 Node `16.14.0`
  - 当前仓库内置的一键脚本默认使用 `nvm` 切到 `16.20.2`
- Go 编译需要 `go.rice`
- Windows 交叉编译 SQLite 需要 MinGW，因为 `github.com/mattn/go-sqlite3` 使用 CGO

## 推荐工具链版本

除非你已验证过新版本可用，否则使用以下版本：

- Go：1.19 到 1.23
- Node.js：16.x
- Yarn：1.x
- `go.rice`：最新可安装版本
- MinGW 交叉编译器：
  - `x86_64-w64-mingw32-gcc`
  - `x86_64-w64-mingw32-g++`

## 安装构建依赖

### macOS

使用 Homebrew 安装示例：

```bash
brew install go node@16 yarn mingw-w64
go install github.com/GeertJohan/go.rice/rice@latest
```

如果使用了 `node@16`，确保你的 shell 实际加载的是这个版本。

### Ubuntu / Debian

```bash
sudo apt update
sudo apt install -y \
  build-essential \
  gcc-mingw-w64 \
  g++-mingw-w64 \
  make \
  nodejs \
  npm \
  yarnpkg

go install github.com/GeertJohan/go.rice/rice@latest
```

如果需要特定使用 Node 16，使用 `nvm` 或你喜欢的版本管理工具。

## 本地后端构建（验证用）

这只是验证 Go 后端能否编译，不会生成 Windows 发布包：

```bash
go build -o /tmp/statping-local ./cmd
```

## 完整生产构建流程

从仓库根目录运行以下命令。

### 1. 构建前端

```bash
cd frontend
yarn install
# 重要：如果 Node.js >= 17，需要设置以下环境变量
export NODE_OPTIONS=--openssl-legacy-provider
yarn build
cd ..
```

预期结果：
- `frontend/dist/` 目录存在

### 2. 复制前端资源到 `source/dist`

```bash
rm -rf source/dist
cp -r frontend/dist source/
cp -r frontend/src/assets/scss source/dist/
cp frontend/public/robots.txt source/dist/
```

预期结果：
- `source/dist/base.gohtml`
- `source/dist/css/...`
- `source/dist/js/...`
- `source/dist/scss/...`
- `source/dist/robots.txt`

### 3. 将前端资源嵌入 Go 代码

```bash
cd source
rice embed-go
cd ..
```

预期结果：
- `source/rice-box.go` 被生成

### 4. 编译当前平台二进制文件（验证用）

```bash
VERSION="$(git describe --tags --always --dirty 2>/dev/null || echo dev)"
COMMIT="$(git rev-parse HEAD)"

go build -a \
  -ldflags "-s -w -X main.VERSION=$VERSION -X main.COMMIT=$COMMIT" \
  -o statping ./cmd
```

## 编译 Windows amd64 二进制文件

这是 Windows 的主要打包流程：

如果你想直接一键完成前端构建、资源嵌入、Windows `amd64` 编译和 zip 打包，可以直接运行：

```bash
./sh/build-windows-amd64.sh
```

这个脚本会自动：

1. 加载 `nvm`
2. 执行 `nvm install/use 16.20.2`
3. 构建前端
4. 复制资源到 `source/dist`
5. 运行 `rice embed-go`
6. 编译 `windows/amd64`
7. 输出 `build/statping-windows-amd64.zip`

```bash
VERSION="$(git describe --tags --always --dirty 2>/dev/null || echo dev)"
COMMIT="$(git rev-parse HEAD)"

mkdir -p releases/statping-windows-amd64

CGO_ENABLED=1 \
CC=x86_64-w64-mingw32-gcc \
CXX=x86_64-w64-mingw32-g++ \
GO111MODULE=on \
GOOS=windows \
GOARCH=amd64 \
go build -a \
  -ldflags "-s -w -extldflags -static -X main.VERSION=$VERSION -X main.COMMIT=$COMMIT" \
  -o releases/statping-windows-amd64/statping.exe ./cmd
```

可选打包步骤：

```bash
mkdir -p build
zip -j build/statping-windows-amd64.zip releases/statping-windows-amd64/statping.exe
```

## 使用现有 Makefile 构建 Windows 版本

仓库已有 Windows 构建目标：

```bash
make build-win
```

但实际上你应该了解：

- `make build-win` 假设 MinGW 编译器已存在
- `make build-win` 不会自己构建前端
- 如果想要完整的发布包，在 Windows 构建前必须先嵌入前端资源
- `make build-all` 是面向 Linux 的，假设使用 `apt install ...`
- Makefile 仍包含 `windows/386`，但仓库文档和预期运行时支持应首先考虑 `windows/amd64`

可靠的打包顺序：

```bash
make frontend-build
cd source && rice embed-go && cd ..
make build-win
```

## Windows 运行时目录结构

在 Windows 机器上创建一个可写的工作目录，例如：

```text
C:\Statping
```

部署后推荐的内容结构：

```text
C:\Statping\statping.exe
C:\Statping\config.yml         # 设置后创建或复制进来
C:\Statping\statping.db        # 使用 SQLite 时
C:\Statping\assets\...         # 可选，仅在使用导出的资源时
C:\Statping\logs\...           # 运行时创建
```

## 在 Windows 上运行

打开 `cmd.exe` 或 PowerShell 并运行：

```powershell
$env:STATPING_DIR="C:\Statping"
cd C:\Statping
.\statping.exe --port 8080
```

然后打开浏览器访问：

```text
http://localhost:8080
```

如果 `config.yml` 还不存在，Statping 会进入安装模式，让你可以从浏览器初始化应用。

## Windows 上的数据库选项

### SQLite

适合快速本地部署的最佳选择：
- 配置最简单
- 数据库文件默认位于 `STATPING_DIR\statping.db`
- 无需外部数据库服务

### MySQL / PostgreSQL

如果想要外部化状态或多主机操作：
- 设置相应的环境变量或配置 `config.yml`：
  - `DB_CONN`
  - `DB_HOST`
  - `DB_PORT`
  - `DB_USER`
  - `DB_PASS`
  - `DB_DATABASE`

示例：

```powershell
$env:STATPING_DIR="C:\Statping"
$env:DB_CONN="postgres"
$env:DB_HOST="127.0.0.1"
$env:DB_PORT="5432"
$env:DB_USER="statping"
$env:DB_PASS="password"
$env:DB_DATABASE="statping"
.\statping.exe --port 8080
```

## 将 Statping 作为 Windows 服务运行

本仓库只包含 Linux `systemctl` 服务安装逻辑，代码库中没有原生的 Windows 服务安装程序。

实际可行的方案是使用 NSSM：

- 下载 NSSM：https://nssm.cc/download
- 打开提升权限的命令提示符
- 安装服务：

```powershell
nssm install Statping
```

NSSM 建议配置：
- Application path：`C:\Statping\statping.exe`
- Startup directory：`C:\Statping`
- Arguments：`--port 8080`

服务运行环境建议：

```text
STATPING_DIR=C:\Statping
```

安装后启动服务：

```powershell
nssm start Statping
```

## Windows 上的自定义主题支持

如果想要运行时主题重新编译，Windows 机器上需要安装 `sass`：

安装以下任一工具：

```bash
npm install -g sass
```

然后确保 `sass` 在 `PATH` 中，或通过以下方式指定给 Statping：

```powershell
$env:SASS="C:\path\to\sass.cmd"
```

如果不使用自定义主题编译，预构建的内置前端资源通常就足够了。

## Windows 上的 Docker 替代方案

如果没有特别需要原生的 `.exe`，Docker Desktop 比维护 Windows 原生构建链更简单：

快速开始：

```bash
docker compose up -d
```

仓库还包含一个多阶段 `Dockerfile`，已经完成了：
1. 前端构建
2. `rice embed-go`
3. Go 后端构建
4. 运行时镜像组装

## 故障排除

### `rice: command not found`

安装它：

```bash
go install github.com/GeertJohan/go.rice/rice@latest
```

同时确保 `$(go env GOPATH)/bin` 在 `PATH` 中。

### `source/dist` 不存在

说明还没有完成前端构建和复制步骤。

运行：

```bash
cd frontend && yarn install && yarn build && cd ..
rm -rf source/dist
cp -r frontend/dist source/
cp -r frontend/src/assets/scss source/dist/
cp frontend/public/robots.txt source/dist/
```

### `x86_64-w64-mingw32-gcc: command not found`

先安装 MinGW 交叉编译器。没有它，使用 SQLite 的 Windows CGO 构建会失败。

### Windows Shell 上前端构建失败

使用以下环境代替原生的 `cmd.exe`：
- WSL
- Git Bash
- macOS/Linux
- CI runner

因为当前的 frontend 脚本使用了 Unix 风格的命令。

### 应用启动但自定义主题失败

安装 `sass` 并确保 Statping 能通过 `PATH` 或 `SASS` 环境变量找到它。

### `error:0308010C:digital envelope routines::unsupported`

这是 Node.js 17+ 与旧版 webpack 的兼容性问题。设置环境变量：

```bash
export NODE_OPTIONS=--openssl-legacy-provider
```

或在命令前加前缀：

```bash
NODE_OPTIONS=--openssl-legacy-provider yarn build
```

## 推荐发布检查清单

1. 使用 Node 16 和 Yarn 1
2. 构建 `frontend/dist`
3. 复制资源到 `source/dist`
4. 运行 `rice embed-go`
5. 构建 `windows/amd64`
6. 打包 `statping.exe` 为 zip
7. 部署到 `C:\Statping` 等可写目录
8. 设置 `STATPING_DIR` 环境变量
9. 先交互式启动一次验证安装
10. 需要时用 NSSM 安装为服务

## 在 macOS 上交叉编译 Windows 版本（完整示例）

如果你在 macOS 上想要一站式完成所有构建（前端+嵌入+Windows二进制），可以使用以下完整流程：

```bash
# 1. 安装依赖（如果还没安装）
brew install go node@16 yarn mingw-w64
go install github.com/GeertJohan/go.rice/rice@latest

# 2. 构建前端
cd frontend
yarn install
export NODE_OPTIONS=--openssl-legacy-provider
yarn build
cd ..

# 3. 复制并嵌入资源
rm -rf source/dist
cp -r frontend/dist source/
cp -r frontend/src/assets/scss source/dist/
cp frontend/public/robots.txt source/dist/
cd source
rice embed-go
cd ..

# 4. 交叉编译 Windows 二进制
mkdir -p releases/statping-windows-amd64
CGO_ENABLED=1 \
CC=x86_64-w64-mingw32-gcc \
CXX=x86_64-w64-mingw32-g++ \
GO111MODULE=on \
GOOS=windows \
GOARCH=amd64 \
go build -a \
  -ldflags "-s -w -extldflags -static -X main.VERSION=$(cat version.txt) -X main.COMMIT=$(git rev-parse HEAD)" \
  -o releases/statping-windows-amd64/statping.exe ./cmd

# 5. 打包
mkdir -p build
zip -j build/statping-windows-amd64.zip releases/statping-windows-amd64/statping.exe

echo "完成！Windows 二进制文件位于：build/statping-windows-amd64.zip"
```
