# 服务端部署与更新手册

> **定位**：这是给维护者照做的服务端运维 SOP，只保留**当前有效**的部署、更新、配置、验收、回滚与排障步骤。
> 历史批次上线记录、逐轮外网实测和旧版变更流水已移出本公开手册，由维护者本地审计留存。
>
> 三条写法约定：
>
> 1. **口令、密钥、令牌一律写成占位符**（`…` / `<…>`）—— 本手册不含任何真值。
> 2. **服务器落地路径一律用 `$ROOT` / `<…>`**（宝塔自身固定目录 `/www/server/panel/vhost/nginx/…`、`/www/wwwlogs/…` 除外）。
> 3. **真实公开域名保留**：`notice.fnthink.*` / `push.fnthink.*` 是客户端填写的公网服务地址。
>
> 最后更新：2026-12-26。

**术语**：

- `$ROOT`：服务器上放 `server/` **内容**的目录（按实际部署替换）。
- 契约文件：`$ROOT/protocol/fnthink-v1.json`（仓库源文件 `server/protocol/fnthink-v1.json`，必须随 `server/` 同批上传）。

---

## 1. 部署拓扑与前置条件

### 1.1 站点与 CDN

| 站点 | 用途 | 前面那层 | 数据边界 |
| --- | --- | --- | --- |
| `notice.fnthink.com` | 大陆站更新/下载/官网/管理后台/账号入口 | 腾讯云 EdgeOne | 独立 `.env`、`data/`、账号 SQLite |
| `notice.fnthink.top` | 海外站更新/下载/官网/管理后台/账号入口 | Cloudflare | 独立 `.env`、`data/`、账号 SQLite |
| `push.fnthink.com` | 大陆幻念推送公网面 | 腾讯云 EdgeOne | 与 `notice.fnthink.com` 共用同一 Node 实例，不服务静态页 |
| `push.fnthink.top` | 海外幻念推送公网面 | Cloudflare | 与 `notice.fnthink.top` 共用同一 Node 实例，不服务静态页 |

两站（`.com` / `.top`）**各自独立部署**：`.env`、密钥、`data/`、账号库不共享、不跨站复制。

### 1.2 两种部署形态

| 形态 | 上传物 | 结果 |
| --- | --- | --- |
| **A. 只装更新服务** | `server/` 内容 | `/api/fnthink/*` 一律 **503**（日志 `[fnthink] 协议入口没有起来`），这是正常的 |
| **B. 更新服务 + 幻念面** | `server/`（契约已含在 `protocol/` 里） | 更新、管理后台、幻念面全部可用 |

形态 A 也保留 `server/protocol/fnthink-v1.json`；以后加装形态 B 只需要补 Nginx 推送域名配置，不要删契约。

### 1.3 运行前置

- Node.js **24 LTS**（`server/package.json` 的 `engines >= 24`；账号模块使用内置 `node:sqlite`）。
- **必须单进程，禁止 PM2 cluster**：服务端状态在进程内 Map 与 `server/data/*.json`，SSE waiter 与一次性票也在当前进程。`pm2 start ... -i N` / `pm2 scale` 会让消息和 SSE 落到不同进程，还可能并发覆盖 JSON。
- 启动有单实例硬闸：cluster worker 会拒绝启动；同一 `DATA_DIR` 被第二个进程占用也会拒绝。正常日志应有 `[single-instance] 检查通过（pid=…，锁=…）`。若 `kill -9` 留下 `server/data/.single-instance.lock`，确认旧进程已不存在后删除该锁文件再启动。
- 对外只开放 **80 / 443**；Node 端口（默认 `3456`）不对公网开放。
- 宝塔面板环境不需要 PHP / MySQL / phpMyAdmin，只装 Nginx、Node.js 24 LTS（或 PM2 管理器）。

### 1.4 三条绝对禁令

1. 绝不 `rsync --delete` / SFTP 镜像同步 —— 会删掉 `data/` 下的管理员 TOTP、设备表、配对关系、端点与消息数据。
2. 绝不覆盖 `data/`（包括但不限于 `totp.json`、`version.*.json`、`fnthink_*.json`、`account/`）。
3. 绝不覆盖 `.env`（真实密钥与站点配置）。

---

## 2. 首次部署（更新服务，形态 A）

```bash
# 1) 确认运行时
node -v            # 期望 v24.x

# 2) 上传代码（在仓库根执行；user@host 换成实际）
rsync -av --dry-run --exclude 'data/' --exclude '.env' --exclude 'node_modules/' ./server/ user@host:$ROOT/
#    清单里不得出现 data/、.env、node_modules/，确认无误后去掉 --dry-run 再跑一次

# 3) 安装依赖
ssh user@host 'cd $ROOT && npm ci'

# 4) 配置 .env
ssh user@host 'cd $ROOT && cp .env.example .env'
#    至少填：PORT、NODE_ENV、ADMIN_TOKEN_HASH、ENCRYPTION_KEY、TRUST_PROXY
#    完整变量见 §4.1
node -e "console.log(require('bcryptjs').hashSync('<管理员令牌>', 10))"    # → ADMIN_TOKEN_HASH
node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"   # → ENCRYPTION_KEY（64 hex）

# 5) 启动（fork 单进程）
pm2 start server.js --name update-server
pm2 save && pm2 startup

# 6) 本机自检
curl -s localhost:3456/health
curl -s "localhost:3456/api/version/check?version=<当前版本>&build=<当前构建号>&platform=android" | head -c 200
```

最小 `.env` 关键项：

```dotenv
PORT=3456
NODE_ENV=production
ADMIN_TOKEN_HASH=…
ENCRYPTION_KEY=…
TRUST_PROXY=1                  # 单层 Nginx；Nginx+CDN 按实际跳数（通常 2）
DATA_DIR=<绝对路径>/data
```

- `UPDATE_REGION` 按站点设置：大陆站 `cn`，海外站 `global`（不设也按 `global`）；写其他值进程会启动报错退出。详见 §4.4。
- 账号/验证码/SMTP/指标面等可选配置按 §4.1 在同一个 `.env` 追加，不要删除已有基础项。
- 宝塔面板部署差异见 §2.3。

### 2.1 首次部署 Nginx

更新站点 `notice.*` 和推送站点 `push.*` 的反向代理配置统一见 §4.2。上线后按 §5 做验收。

### 2.2 加装幻念推送公网面（形态 B）

增量操作：不改 `data/`、`.env` 通常不用动，只需补 Nginx 推送站点，重启进程即可。

```bash
# 确认契约在位
ls -l $ROOT/protocol/fnthink-v1.json

# 仅当上次是挑文件覆盖、漏了 protocol/ 子目录时才补传
rsync -av ./server/protocol/fnthink-v1.json user@host:$ROOT/protocol/
```

非常规契约路径或洪水闸调整（一般不用设）：

```dotenv
#FNTHINK_CONTRACT=<契约绝对路径>/fnthink-v1.json   # 默认 $ROOT/protocol/fnthink-v1.json
#RATE_LIMIT_FNTHINK_MAX=300                        # 公网面整面每 IP 洪水闸，默认 300/分钟
```

然后按 §4.2 给 `push.fnthink.*` 建站点并加载配置，重启后核对启动横幅：

```bash
pm2 restart update-server && pm2 logs update-server --lines 40
```

横幅应包含协议入口、逐端点限流档位、`面的总量闸门…`、`请求体上限（公网面，取自契约 limits.requestBodyMaxBytes）：65536 字节`。
缺少或出现 `（协议面没有起来…）` / `⚠ 请求体上限没挂上` ⇒ 契约缺失、非法或与服务端版本不匹配，先排查契约文件。

### 2.3 宝塔面板部署差异（BT Panel）

宝塔 = Nginx + 可视化进程/文件/证书管理。菜单名随版本略有差异，点不出来就用等价命令。

**与已有部署的关系（先读）**：

- 若 `notice.fnthink.top` 已跑在手工 Nginx 配置上，**不要在宝塔里重新建同名站点**，否则可能 `duplicate server_name` / 80 端口争用。
- 只想加推送面：在宝塔里**只新建推送站点**（一个站点可绑两个推送域名）。
- 想让宝塔接管全部：把现有站点 conf 原样贴入宝塔站点「配置文件」，`nginx -t` 后立刻回归 `notice.*` 的 `/api/version/check`。

**首次准备**：

1. 面板安装命令从官网当前页面获取；软件商店确认 Nginx 已装，不装 PHP / MySQL / phpMyAdmin。
2. 软件商店安装 Node.js 版本管理器（或 PM2 管理器），装 Node 24 LTS；等价做法是终端装 Node 24 后 `npm i -g pm2`。
3. 上传代码：本地打 zip（排除 `data/`、`.env`、`node_modules/`），面板文件 → 进入 `$ROOT` → 上传解压覆盖；上传前 `unzip -l` 核对清单。终端方式仍是 §2 的 rsync 命令。
4. 更新站点 `notice.fnthink.top` / `notice.fnthink.com`：网站 → 添加站点（不勾 FTP/数据库）→ 反向代理到 `http://127.0.0.1:3456`，发送域名 `$host`；站点配置文件核对 §4.2 的三行 `proxy_set_header` 与 `client_max_body_size 2m;`；SSL 申请 Let's Encrypt 后**复查反代头没有被模板覆盖**。
5. 推送站点配置见 §4.2 的完整 Nginx 形状（宝塔中把 `access_log` 路径换成 `/www/wwwlogs/push.fnthink.top.log`）。
6. 启动进程：网站 → Node 项目 → 启动文件 `server.js`、端口 `3456`、运行目录 `$ROOT`、用户 `www`；或终端 `cd $ROOT && pm2 start server.js --name update-server && pm2 save && pm2 startup`。
   ⚠ **运行目录错 = 读不到 `.env` = 启动即退**（日志会提示密钥未配置）。
7. 面板安全：安全页不要放行 `3456`；面板自身改入口、开二次验证、限制面板 IP。
8. 备份：计划任务 → 备份目录，把 `$ROOT/data` 每日备份到代码目录外的 `<BACKUP_DIR>`，保留 14 天；恢复时只恢复代码，不能把 `data/` 回滚。

---

## 3. 日常更新（每次改动上线）

```bash
# ① 本地门禁（改了 server/ 或发布前）
cd server
npm run server:verify     # 头块与清单一致
npm test                  # 服务端契约测试全绿

# ② 备份（每次更新前先做）
ssh user@host 'cp -a $ROOT/data <BACKUP_DIR>/data-$(date +%F-%H%M)'

# ③ 上传（在仓库根执行）
rsync -av --dry-run --exclude 'data/' --exclude '.env' --exclude 'node_modules/' ./server/ user@host:$ROOT/
#    确认清单含 server-manifest.json 与 server/protocol/fnthink-v1.json，且不含 data/.env/node_modules
#    去掉 --dry-run 执行

# ④ 依赖（仅 package.json / package-lock.json 变化时需要）
ssh user@host 'cd $ROOT && npm ci --omit=dev'

# ⑤ 重启 + 读横幅
ssh user@host 'pm2 restart update-server && pm2 logs update-server --lines 40'

# ⑥ 快速回归（两站各跑；推送域名也各跑一次）
curl -s https://notice.fnthink.top/health
curl -s https://notice.fnthink.com/health
curl -s "https://notice.fnthink.top/api/version/check?version=<当前版本>&build=<当前构建号>&platform=android" | head -c 200
curl -s -o /dev/null -w '%{http_code}\n' -X POST https://push.fnthink.top/api/fnthink/poll \
  -H 'Content-Type: application/json' -d '{}'    # 期望 403
curl -s -o /dev/null -w '%{http_code}\n' -X POST https://push.fnthink.com/api/fnthink/poll \
  -H 'Content-Type: application/json' -d '{}'    # 期望 403
```

更新要点：

- 上传的是 `server/` 整个目录；`server/protocol/fnthink-v1.json` 与代码**同批上传**，不要只传 JS 或只传契约。
- 上传后如果启动日志出现 `契约文件在、也能解析，但内容缺这台服务端要读的数` ⇒ 代码和契约不是同一批，补传同一份契约并重启，不要把整台服务判成坏了（更新服务与管理后台照常）。
- 面板 zip 方式等价于 rsync（无 `--delete` 语义），但压缩包内绝不能带本地 `data/` 与 `.env`。
- 宝塔环境运行目录必须是 `$ROOT`；改完 Nginx 后 `nginx -t && systemctl reload nginx`（reload，不是 restart）。
- 发布账号体系相关改动时，随 `server/` 一起更新 `server/public/account.html` / `account.css` / `account.js` / `account-entry.js` / `captcha.html` / `captcha.js` 与 Cap WASM 资源；Nginx/CDN 放行清单见 §4.2。

---

## 4. 配置参考

### 4.1 `.env` 变量全表

#### 基础与更新服务

| 变量 | 必填 | 默认/示例 | 说明 |
| --- | --- | --- | --- |
| `PORT` | 否 | `3456` | Node 监听端口；只让本机反代访问，不向公网开放 |
| `NODE_ENV` | 是 | `production` | 生产必须为 `production` |
| `ADMIN_TOKEN_HASH` | 是 | `…` | 管理员登录令牌的 bcrypt 哈希（不是明文），生成命令见 §2 |
| `ENCRYPTION_KEY` | 是 | `…` | 64 位十六进制；TOTP、账号归档等加密的根密钥，必须备份，不能更换 |
| `DATA_DIR` | 否 | `$ROOT/data` | 运行时数据目录；不得被上传覆盖 |
| `TRUST_PROXY` | 视部署 | `0` | 反向代理跳数；单层 Nginx 为 `1`，Nginx+CDN 按实际跳数；不设置会把所有请求记到代理 IP |
| `UPDATE_REGION` | 按站点 | `global` | 大陆站 `cn`，海外站 `global`；只允许这两个值 |
| `ALLOWED_ORIGINS` | 否 | 空 | CORS 允许来源，逗号分隔；默认不放行跨域；`*` 放开全部来源（慎用） |
| `RATE_LIMIT_GENERAL_MAX` | 否 | `60` | 一般路由桶每分钟上限 |
| `RATE_LIMIT_AUTH_MAX` | 否 | `5` | 管理认证相关每窗口上限 |
| `DISABLE_IP_BLOCKING` | 否 | 关 | 临时关闭 IP 封锁（仅排障，勿长期开启） |
| `ECHO_TOKEN` | 否 | 空 | `/api/echo` 口令；不设该端点按 404 处理 |

#### 幻念推送 / 地理回读 / 指标面

| 变量 | 必填 | 默认/示例 | 说明 |
| --- | --- | --- | --- |
| `FNTHINK_CONTRACT` | 否 | `$ROOT/protocol/fnthink-v1.json` | 仅契约不放在标准位置时设置绝对路径 |
| `RATE_LIMIT_FNTHINK_MAX` | 否 | `300` | 公网面整面每 IP 每分钟洪水闸；各端点精确额度在契约 `limits` 段，不在 `.env` |
| `FNTHINK_METADATA_RETENTION_DAYS` | 否 | `30` | 幻念投递元数据保留天数（部署者覆盖项） |
| `FNTHINK_ALLOW_INSECURE_ENDPOINT` | 否 | 关 | 仅内网直连时临时允许明文端点，验完关闭 |
| `FNTHINK_GEO_TRUST` | 否 | 空 | 只认 `cf` / `header`（可 `cf,header`）；未声明则地理接口回 `country:null`，客户端按实测时延选站 |
| `FNTHINK_GEO_HEADER` | 否 | 空 | 自建地理头名；需与 `FNTHINK_GEO_TRUST=header` 同时设置 |
| `FNTHINK_EDGE` | 否 | 空 | 边缘展示名（如 `cloudflare` / `edgeone`）；不再从 `cf-*` 推断 |
| `FNTHINK_GEO_ECHO` | 否 | `0` | 临时排查：回请求头名字列表（不含值），测完必须关掉 |
| `METRICS_ENABLED` | 否 | 开 | 写 `0/false/no/off` 关闭指标采集与输出 |
| `METRICS_TOKEN` | 建议 | 空 | `/metrics` 读口令；**不配则 `/metrics` 回 404**（fail-closed） |

#### 账号体系、SMTP 与人机验证（两站各自独立）

| 变量 | 必填 | 默认/示例 | 说明 |
| --- | --- | --- | --- |
| `ACCOUNT_SITE_URL` | 账号开启时 | 站点 HTTPS 地址 | 邮件验证/重置/换绑链接的站点根，末尾不带斜杠 |
| `ACCOUNT_REGISTRATION_MODE` | 否 | `invite` | `open` 公开 / `invite` 邀请制 / `closed` 关闭 |
| `ACCOUNT_INVITE_CODE` | `invite` 模式必填 | `<高熵随机串>` | 每站独立；未填 fail closed |
| `ACCOUNT_DATA_DIR` | 否 | `<DATA_DIR>/account` | 账号库目录，两站不共享 |
| `ACCOUNT_DB_FILE` | 否 | `account.sqlite` | 账号库文件名/路径覆盖 |
| `ACCOUNT_ARCHIVE_RETENTION_DAYS` | 否 | `7` | 网页收信归档保留天数 1–90 |
| `ACCOUNT_ARCHIVE_MAX_RECORDS` | 否 | `200` | 每账号归档上限 1–1000 |
| `SMTP_HOST` | 账号开启时 | `<smtp.example.com>` | 标准 SMTP 主机；与下面几项任一缺失即不启用发信 |
| `SMTP_PORT` | 否 | `465` | 465 通常配 `SMTP_SECURE=true`；587 通常 `false`（STARTTLS） |
| `SMTP_SECURE` | 否 | `true` | 是否直接 SSL/TLS |
| `SMTP_USER` | 账号开启时 | `<登录用户名>` | SMTP 用户名（完整邮箱或授权码账号） |
| `SMTP_PASSWORD` | 账号开启时 | `<授权码/API Key>` | 不绑定服务商，填服务商提供的授权码/应用专用密码 |
| `SMTP_FROM` | 账号开启时 | `<已验证发件地址>` | 发件地址，需在服务商配置 SPF/DKIM/DMARC |
| `SMTP_FROM_NAME` | 否 | `通知推送助手` | 发件人显示名 |
| `CAPTCHA_PROVIDER` | 生产必填 | `.com`=`cap`，`.top`=`turnstile` | `off` 仅限本地开发；`NODE_ENV=production` 下 `off`/缺省 fail closed（`503 captcha_misconfigured`） |
| `CAPTCHA_SECRET` | 生产必填 | `<随机串>` | Cap 至少 32 字节随机串；Turnstile/hCaptcha 用对应 secret；两站不可相同 |
| `CAPTCHA_SITE_KEY` | 视 provider | Turnstile/hCaptcha 站点公钥 | Cap 不需要，留空 |
| `CAPTCHA_VERIFY_URL` | 否 | 空 | 留空用官方地址，仅测试/私有代理覆盖 |

账号配置要点：

- `ENCRYPTION_KEY` 必须沿用该站已有值并离线备份；账号 TOTP 子钥与归档加密子钥由它派生，丢失/更换会导致已启用 TOTP 无法解密、已归档正文无法解锁。
- `.com` 用 `CAPTCHA_PROVIDER=cap`，`.top` 用 `turnstile`；`ACCOUNT_INVITE_CODE` 换值只需改 `.env` 重启，不影响已注册账号。
- 账号库默认 `<DATA_DIR>/account/account.sqlite`（WAL 模式）；建议目录权限 `700`、库文件 `600`。

### 4.2 Nginx 与反向代理

#### 更新站点（`notice.fnthink.top` / `notice.fnthink.com`）

反代目标 `http://127.0.0.1:3456`，确保三行头存在：

```nginx
proxy_set_header Host $host;
proxy_set_header X-Real-IP $remote_addr;
proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
```

- 管理面请求体 ≥1 MB，建议该站点 `client_max_body_size 2m;`；公网推送面仍由应用层契约限制 64 KiB。
- 账号体系站点还需反代/放行以下路径到 Node（不要命中旧静态目录或 CDN 缓存）：`/account.html`、`/captcha.html`、`/account.css`、`/account.js`、`/account-entry.js`、`/captcha.js`、`/cap-widget.js`、`/cap-pako.js`、`/cap-wasm/*`、`/api/account/*`。
- `/api/account/*` 使用 `Cache-Control: no-store`，CDN 侧也建议不缓存；WASM 保持 `Content-Type: application/wasm`。
- EdgeOne（`.com`）：不要对 `/api/account/*` 启用人机校验/频控挑战；对 `account.html` 关闭 HTML 自动注入/JS 优化；不要改写 `/cap-wasm/*.wasm`。
- Cloudflare（`.top`）：不要对 `/api/account/*` 启用 Under Attack/Managed Challenge；对 `account.html` 关闭 Rocket Loader/Auto Minify；CSP 已按 `CAPTCHA_PROVIDER=turnstile` 放行 Turnstile 脚本与 iframe。
- 不要把 `.env` 放进任何静态目录；`server/data/` 不对外暴露。

#### 推送站点（`push.fnthink.top` + `push.fnthink.com`）

建议新建独立站点，不把推送域名塞进更新站点块。完整配置形状（宝塔面板把 `access_log` 路径换成 `/www/wwwlogs/push.fnthink.top.log`，证书路径按实际替换）：

```nginx
# server{} 之外、http{} 内：访问日志脱敏（配对口令在路径段）
map $request_uri $safe_uri {
    default            $request_uri;
    ~^/api/fnthink/p/  "/api/fnthink/p/[redacted]";
}
log_format safe '$remote_addr - $remote_user [$time_local] "$request_method $safe_uri $server_protocol" '
                '$status $body_bytes_sent "$http_referer" "$http_user_agent"';

server {
    listen 80;
    server_name push.fnthink.top push.fnthink.com;
    rewrite ^(.*)$ https://$host$request_uri permanent;
}
server {
    listen 443 ssl;
    server_name push.fnthink.top push.fnthink.com;
    ssl_certificate     /etc/letsencrypt/live/push.fnthink.top/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/push.fnthink.top/privkey.pem;

    client_max_body_size 64k;
    client_header_timeout 10s;
    client_body_timeout   10s;
    send_timeout          30s;
    # CDN 在前，不做按 $remote_addr 的 limit_req / limit_conn（见 §4.3）

    # SSE 门铃：必须关缓冲，读超时 > 心跳 20s
    location = /api/fnthink/stream {
        proxy_pass http://127.0.0.1:3456;
        proxy_http_version 1.1;
        proxy_set_header Connection "";
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_buffering off;
        proxy_cache off;
        proxy_read_timeout 3600s;
    }
    location ^~ /api/fnthink/ {
        proxy_pass http://127.0.0.1:3456;      # ⚠ 无尾斜杠；有尾斜杠会把前缀吃掉导致整面 404
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_read_timeout 60s;
    }
    location ^~ /health {
        proxy_pass http://127.0.0.1:3456;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    }
    location / { return 404; }     # 管理后台/官网只从 notice.* 进

    access_log /var/log/nginx/push.access.log safe;
}
```

要点：

- `/poll` 长轮询最多挂 45 秒，`proxy_read_timeout` 必须大于 45 秒；`/stream` SSE 必须 `proxy_buffering off` 且读超时大于 20 秒心跳。
- 目标 URL 必须是 `http://127.0.0.1:3456`，末尾不要带 `/`；宝塔添加两条反代：`/api/fnthink/` 与 `/health`。
- 站点只放这两个 location（外加 `/stream` 精确匹配与 `/` 404）；不需要 WebSocket/PHP/静态目录。漏配 SSE 时客户端会退回长轮询，不丢消息。
- `server_name` 只写已完成 DNS 解析且证书覆盖的域名；新增域名时先加 DNS 与 SAN 证书，再改 `server_name` 并 reload。两个推送域名可以由同一个站点覆盖，也可以用两个独立站点/证书，但每次改配置要确认每个域名都生效。
- 证书三层各自自动续期：Cloudflare（`.top` 边缘）、EdgeOne（`.com` 边缘）、源站 Let's Encrypt；项目不内置证书，源站 Let's Encrypt 需在面板/系统中保持自动续期。
- 修改配置后：`nginx -t && systemctl reload nginx`。
- **反代是 HTTPS 的唯一出口**：服务端不判 scheme，3456 对公网开放则明文也能投递，所以只放行 80/443。

### 4.3 CDN、限流与真实 IP 口径

- `.top` 在 Cloudflare，`.com` 在腾讯云 EdgeOne；源站 Nginx 的 `$remote_addr` 是边缘节点 IP，不是真实客户端 IP。
- **不在 Nginx 做 per-IP `limit_req` / `limit_conn`，不上 fail2ban/iptables**：会按边缘 IP 聚桶误伤用户；应用层已有 IP 限流与 429（带 `Retry-After` 与额度窗口头）。
- 端口层只做三件事：
  1. **收口源站入口**：安全组/宝塔防火墙只放行 80/443（仅 CDN 回源段或回源鉴权），3456 不可公网直连。
  2. **边缘限流**：CDN 速率限制只打高敏路径（`/api/admin*`、`/api/fnthink/register`、`/api/fnthink/p/*`），阈值放宽（如每 IP 10 秒 100 次量级）；精确配额仍由应用层契约 `limits` 负责。
  3. **Nginx 只加与 IP 无关的超时**：`client_header_timeout 10s; client_body_timeout 10s; send_timeout 30s;`。
- 不要改 `/poll` 与 `/stream` 的长超时，不要把 `client_max_body_size 64k` 调小。
- `TRUST_PROXY` 必须与实际链路跳数一致（单层 Nginx `1`，Nginx+CDN 通常 `2`）；若真实 IP 链路未确认，不要把 `TRUST_PROXY` 设为与链路不符的值。
- 公网面入口按契约 `limits` 做 IP/设备/端点分层限流；容量拒绝（设备表/配对/端点满）与限流区分见契约与 `/metrics`。

### 4.4 两站版本文件（`version.*.json`）

`/api/version/check` 的 `downloads` 由管理后台填写；两站必须各读自己的文件：

| 站点 | `.env` | 读取文件 | 下载地址应落在 |
| --- | --- | --- | --- |
| 大陆站（`.com`） | `UPDATE_REGION=cn` | `$ROOT/data/version.cn.json` | `cdn.fnthink.com` |
| 海外站（`.top`） | `UPDATE_REGION=global`（或不设） | `$ROOT/data/version.global.json` | `cdn2.fnthink.top` |
| 旧文件 | — | `$ROOT/data/version.json`（仅在站点文件缺失时只读兜底） | 无；管理面不再写它 |

旧 `version.json` 已降级为只读兜底；建议两台各做一次退役，**先验证按站点文件在、接口版本号一致，再改名归档，不直接删**：

```bash
ssh user@host 'ls -l $ROOT/data/version.*.json'
curl -s https://<站点>/api/version/check | grep -o '"latestVersion"[^,]*'
ssh user@host 'cd $ROOT/data && mv version.json version.json.legacy-$(date +%Y%m%d)'
curl -s https://<站点>/api/version/check | grep -o '"latestVersion"[^,]*'
# 版本号变空或变旧 ⇒ 立刻把文件 mv 回去并检查 UPDATE_REGION
```

`data/` 不随 rsync 上传 ⇒ 新装机要手工放一份按站点模板，或首次在管理后台保存让服务端自动创建；回归时两台各检查下载域名只出现本站的 CDN。

### 4.5 数据目录、账号库与备份

- 运行时数据在 `<DATA_DIR>`（默认 `$ROOT/data`）：`totp.json`、`version.*.json`、`fnthink_*.json`、账号目录 `account/`。
- 账号库首次启动自动创建 `<DATA_DIR>/account/account.sqlite`（WAL 模式，伴生 `-wal` / `-shm`），不写设备 JSON 数据。
- 备份：停服务后连同 `account.sqlite`、`-wal`、`-shm` 一起复制；或 `sqlite3 account.sqlite ".backup <目标路径>"` 在线一致备份。不要在运行中只复制主库文件。
- 上传、恢复代码时绝不覆盖 `data/` 或 `.env`；更换 `DATA_DIR` 前先迁移整个账号目录与账号库伴生文件。
- `.env` 与 `ENCRYPTION_KEY` 必须离线备份：丢失后管理员 TOTP、账号 TOTP、归档正文无法恢复。

---

## 5. 上线验收与健康检查

两站（`notice.fnthink.com` / `notice.fnthink.top`）与两个推送域名（`push.fnthink.com` / `push.fnthink.top`）**分别跑**；至少覆盖更新站和推送面各一次。

### 5.1 基础更新服务与推送面

```bash
curl -s  https://notice.fnthink.top/health                                     # {"status":"ok",…}
curl -s "https://notice.fnthink.top/api/version/check?version=<当前版本>&build=<当前构建号>&platform=android"   # {"code":0,…}
curl -s -X POST https://push.fnthink.top/api/fnthink/poll -H 'Content-Type: application/json' -d '{}'
curl -s -o /dev/null -w '%{http_code}\n' -X POST https://push.fnthink.top/api/admin/login   # 期望 404
curl -s -X POST https://push.fnthink.top/api/fnthink/poll -H 'Content-Type: application/json' \
     -d "{\"pad\":\"$(head -c 70000 /dev/zero | tr '\0' 'x')\"}"                              # 期望 413 + {}
curl -s -o /dev/null -w '%{http_code}\n' -H 'Range: bytes=0-0' https://push.fnthink.top/apks/  # 期望 404
```

| 结果 | 含义 | 处理 |
| --- | --- | --- |
| `/health` 非 200 | Node 没起 / 端口不对 | `pm2 logs` 看栈 |
| `version/check` 非 `{"code":0}` | 更新通道异常 | 立刻回滚（§6） |
| 推送面 403 `rejected_unsigned` | 协议面正常 | — |
| 推送面 503 | 契约没找到或版本不匹配 | 检查 `$ROOT/protocol/fnthink-v1.json`，补传同批契约并重启 |
| 推送面 404 | Nginx 没写推送域名或反代尾斜杠 | 对照 §4.2 检查 `server_name`、`proxy_pass` 与 location |
| 大 body 回 HTML 413 | Nginx `client_max_body_size` < 64k | 调回 `64k` |
| 推送面 429 | 触到限流（探针连发正常） | 等窗口，`Retry-After` 有秒数 |

宝塔补充：`POST /api/admin/login` 在推送域名应为 404，推送域名不服务 `/apks/` 静态目录。两个推送域名各跑一遍；只在一个域名生效时检查它们是否是两个独立站点/证书。

### 5.2 地理回读 `/api/version/region`

```bash
curl -si https://notice.fnthink.top/api/version/region | grep -iE '^(cache-control|vary)|^\{'
curl -si https://notice.fnthink.com/api/version/region | grep -iE '^(cache-control|vary)|^\{'
```

- 期望：可用时返回 `country` 与 `source`；`.top` 设 `FNTHINK_GEO_TRUST=cf` 时通常为 `cf-ipcountry`；`.com`（EdgeOne）若没有可信地理头，回 `country:null` + `source:"none"` 是正常现象（客户端自动按实测时延选站）。
- `edge:"unknown"` 是正常：边缘名只由 `FNTHINK_EDGE` 声明（如 `cloudflare` / `edgeone`），不再从 `cf-*` 推断。
- 若 `.com` 不信任客户端可伪造的 `cf-ipcountry`，必须**不要**在 `.com` 设置 `FNTHINK_GEO_TRUST=cf`；`sawCfHeaders` 只作为事实字段。
- 要排查 EdgeOne 自己的地理头：临时设 `FNTHINK_GEO_ECHO=1` → 重启 → 外网 curl 读 `headerNames` → 把候选头名填 `FNTHINK_GEO_HEADER=<头名>` 且 `FNTHINK_GEO_TRUST=header`、`FNTHINK_EDGE=edgeone` → 重启确认 `source` 变为 `geo-header` → **删掉/关闭 `FNTHINK_GEO_ECHO` 再重启**。
- 缓存判据：`Cache-Control` 必须包含 `no-store`；`Vary` 宜含 `cf-ipcountry`；若被共享缓存改坏，按 §4.2 在反向代理补头。`404` 检查是否没部署该版本或被反代挡掉。

### 5.3 指标面 `/metrics`

```bash
curl -s -H "Authorization: Bearer $METRICS_TOKEN" http://127.0.0.1:3456/metrics | head -20
```

- 不带口令回 401（若未配 `METRICS_TOKEN` 则回 404，与未知路由同形）；看到 `notice_process_*` / `notice_http_*` / `notice_security_*` / `notice_fnthink_*` 即正常。
- 不要把 `/metrics` 加入公网 server block 白名单；跨机器采集走内网，并必须带 token。不要把 token 放 query，只放 `Authorization` 请求头。
- 容量拒绝三档计数器各带 `notice_fnthink_device_cap_denied_total` / `pair_cap_denied_total` / `endpoint_cap_denied_total`；容量拒绝不带 `Retry-After` 与额度窗口头，按计数器名称区分。

### 5.4 账号体系上线验收（两站分别执行）

1. 配置：`curl -s https://notice.fnthink.com/api/account/config` 应返回 `registrationMode`、`inviteRequired`、`mailConfigured:true`、`captcha.provider:"cap"`（`.com`）/ `"turnstile"`（`.top`）、`siteUrl`；响应不得出现 `CAPTCHA_SECRET` / `SMTP_PASSWORD`。
2. 响应头与静态资源：
   ```bash
   curl -sI https://notice.fnthink.com/account.html | grep -i -E 'content-security-policy|cache-control'
   curl -sI https://notice.fnthink.com/api/account/me | grep -i cache-control   # no-store；未登录 401
   curl -sI https://notice.fnthink.com/cap-wasm/cap_wasm_bg.wasm | head -n 5    # 200 + application/wasm
   ```
3. 页面：`/account.html` 登录表单正常；首页顶栏/移动菜单/页脚入口可见，登录后显示个人中心；中文/英文文案正确。
4. 注册闭环：验证码组件加载（`.com` Cap / `.top` Turnstile）→ 邀请码正确 → 待验证 → 收到 `SMTP_FROM` 邮件且链接域名正确 → 点击验证进入个人中心。
5. 负向：错邀请码 `403 invite_invalid`；缺少/错误验证码 `400 captcha_required` / `captcha_invalid`；生产 `CAPTCHA_PROVIDER=off` 返回 `503 captcha_misconfigured`。
6. 账号安全：连续输错密码触发人机验证；开启 TOTP 后动态码/恢复码登录；发信失败查服务端 `[account]` 日志、SMTP 连通性与授权码；`mailConfigured` 应为 `true`。
7. 账号数据功能：导出数据需密码（启用 TOTP 时加动态码/恢复码）下载 `fnthink-account-export-YYYYMMDD.json`；注销需密码 + TOTP + 用户名确认，成功后旧会话/旧密码失效、设备绑定释放；`captcha.html` 返回对应站点 CSP。
8. Android 联调（安装含账号代码的新包）：登录/验证码 WebView、绑定设备、状态上报开关、第三期网页收信归档解锁/快捷请求/可信设备确认分别在两台设备验证；关闭「在官网展示状态」后不再上报新快照。

### 5.5 中文探针姿势

**发出去**：Windows/Git Bash 命令行里的中文可能按 GBK 传给 curl，中文一律先按 UTF-8 落盘，再用 `--data-binary @`：

```bash
LC_ALL=C tr -d '\000-\177' < payload.json | wc -c    # 0=全 ASCII；>0=有非 ASCII 字节
curl -s -X POST https://push.fnthink.top/api/fnthink/message \
     -H 'Content-Type: application/json' --data-binary @payload.json
```

**读回来**：不要用终端显示判断，验字节才是真相：

```bash
curl -s ... | iconv -f UTF-8 -t UTF-8 > /dev/null && echo "合法 UTF-8" || echo "不是"
curl -s ... | python -c "import sys,json;d=sys.stdin.buffer.read();print(len(json.loads(d.decode('utf-8'))))"
```

- 设备侧 decode 规则：`application/json`（含或不含 `charset=utf-8`）按 UTF-8；`text/plain` 或缺失 Content-Type 会按 latin-1 解成乱码。**不要把响应头改成 `text/*` 或吃掉 Content-Type**。
- 中文 Windows 上 `python -c` 可能因 GBK 控制台崩在编码上：探针脚本写报告文件再读，不往 stdout 打中文。

### 5.6 管理面运维接口（按需）

管理面 `/api/admin/*` 需要管理员登录后带 `x-session-id`；详细请求/响应以 `server/README.md` 与契约 `server/protocol/fnthink-v1.json` 为准。常用只读/处置口：

- `GET /api/admin/fnthink/devices`：设备与状态列表；冻结/解冻/吊销用对应 `/devices/freeze`、`/devices/revoke` 等口，`revoke` / `revokeAll` 需 `confirm:true`。
- `GET /api/admin/fnthink/alerts`：限流告警（内存环，重启清空；`persisted:false` 表示仅进程内）。
- `GET /api/admin/fnthink/endpoints`：端点与调用日志（仅元数据，不应含正文/口令）；端点创建返回的 `secret` 只出现一次。
- `GET /api/admin/fnthink/messages`：投递状态/时间线只读视图；不应出现正文、密信封或 dedupe 摘要。

部署侧规则：这些接口依赖契约里的 `ops` / `revocation` / `alerts` 等段；**任何涉及契约的改动都必须让 `server/` 与 `fnthink-v1.json` 同批上线**。

---

## 6. 回滚与备份恢复

```bash
# 代码与契约同版本一起回滚（契约在上一份 server/ 的 protocol/ 里）
rsync -av --exclude 'data/' --exclude '.env' --exclude 'node_modules/' <上一份 server/> user@host:$ROOT/
ssh user@host 'cd $ROOT && npm ci --omit=dev'    # 仅依赖变化时需要
ssh user@host 'pm2 restart update-server && pm2 logs update-server --lines 20'
```

- `data/` 从未被覆盖，不需要动；要回到某个数据时点：停进程 → `cp -a <BACKUP_DIR>/data-<时间>/. $ROOT/data/`（账号库连同 `-wal`/`-shm` 一起）→ 起进程。
- 账号改动回滚：回退 `server/` 代码并重装旧 `package-lock`，**保留 `data/account/` 与 `.env` 不动**；旧代码不认识新增 `.env` 变量不影响启动；再次升级回来账号数据仍在。官网静态文件回滚时一并回退 `public/account*` 与 `index.html`。
- 回滚后至少跑 §5.1 的 `/health`、`/api/version/check` 与推送面 403 检查。

---

## 7. 排障速查

| 日志/现象 | 原因 | 处理 |
| --- | --- | --- |
| `[fnthink] 协议入口没有起来` | 契约缺失/非法/版本不认 | 看后面点名的文件与键；重传契约或修 `FNTHINK_CONTRACT` |
| `契约文件在、也能解析，但内容缺这台服务端要读的数` | 代码与契约不是同一批 | 只补传同批 `server/protocol/fnthink-v1.json`，`.env` 不用动 |
| `请求体上限没挂上` | 同上（体积闸也读契约） | 同上 |
| `[fnthink:ratelimit] 端点种类未登记` | 加了路由没进契约名单 | 把端点加入契约 `limits` 的三份名单之一 |
| `Unhandled error:` + 500 | 代码 bug | 完整栈在 `pm2 logs`；先回滚代码+契约 |
| 全体设备 429 且 `TRUST_PROXY` 未设 | 反代后共用出口 | `.env` 设与实际跳数一致的 `TRUST_PROXY` 并重启 |
| 管理后台登不进 | `data/totp.json` 丢或会话表坏 | 见 README「手动重置二步验证」 |
| 单机启动拒绝 / 锁冲突 | cluster 启动或同一 `DATA_DIR` 已被占用 | 改回 fork 单进程；确认旧进程不在后删除残留 `.single-instance.lock` |
| 进程反复重启，日志“密钥未配置” | 运行目录不对，`.env` 没读到 | 宝塔 Node 项目运行目录设为 `$ROOT`（或 `cd $ROOT` 后启动） |
| 502 Bad Gateway | Node 未起 / 端口不符 | 查 Node 项目日志、`pm2 logs update-server` |
| `duplicate server_name` | 手工 conf 与宝塔 conf 同时存在 | 二者留一，删除/停用重复站点配置 |
| 站点 404 | 反代未配 / 域名未绑到该站点 / `proxy_pass` 带尾斜杠 | 对照 §4.2；推送目标必须 `http://127.0.0.1:3456` 无尾斜杠 |
| `/metrics` 返回 404 | 未配置 `METRICS_TOKEN` 或 `METRICS_ENABLED=0` | 配 token 后重启；404 是刻意 fail-closed，不是 401 |
| 证书申请失败 / 到期断连 | 解析未生效 / 80 被占 / 站点未绑域名 / 边缘证书未续期 | 检查 DNS、端口占用与自动续期；三层证书各自续期 |
| 改动只在一个推送域名生效 | `.top` 与 `.com` 可能分属两个站点或两份边缘配置 | 确认两个域名各自的 Nginx 站点与 CDN 配置都已更新 |
| 访问日志出现明文配对口令 | Nginx 站点没挂脱敏 `log_format safe` | 按 §4.2 增加 `map`/`log_format` 并在站点 `access_log ... safe` 后 reload |