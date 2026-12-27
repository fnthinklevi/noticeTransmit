(function () {
  'use strict';

  // ================= 多语言 =================
  const I18N = {
    zh: {
      brand: '通知推送助手',
      home: '返回首页',
      footer: '账号体系为默认不启用的可选功能，用于管理已绑定设备与查看状态。你当前站点的账号数据仅保存在本站独立账号库，与其他站点 / 实例相互独立、不互通；事务邮件经本站配置的 SMTP 发送。头像属于可选功能：默认使用本地生成的首字母头像，不上传任何数据；只有你主动选择图片更换头像时，图片才会先在设备或当前浏览器本地压缩（不超过 256×256、64KB），随后上传，服务端完整解码校验并统一重编码为 256×256 JPEG（不超过 64KB，不含 EXIF 与尾随数据）后静态保存在当前所选站点的服务端账号数据库中（非端到端加密），用于本人多端展示；不同站点不互通；更换头像、恢复默认头像、退出登录（清理本机缓存）或注销账号时，服务端图片与本机缓存按对应规则删除，数据导出包含头像。可在个人中心导出数据或自助注销账号。',
      loading: '加载中…',
      loadFailed: '加载失败，请检查网络后重试',
      retry: '重试',
      error: '操作失败，请稍后重试',
      retryAfter: '（{n} 秒后可重试）',
      loginTitle: '登录账号',
      loginSub: '使用邮箱或用户名登录，管理已绑定的设备与安全设置。',
      identifier: '邮箱或用户名',
      identifierPlaceholder: 'name@example.com 或用户名',
      password: '密码',
      login: '登录',
      loggingIn: '登录中…',
      noAccount: '还没有账号？',
      registerLink: '注册账号',
      registerClosed: '当前站点已关闭注册',
      forgotLink: '忘记密码？',
      captchaLoginHint: '请先完成上方人机验证，再点击登录。',
      captchaHint: '请先完成上方人机验证。',
      captchaMisconfigured: '站点尚未正确配置人机验证，暂时无法提交，请联系站点管理员。',
      captchaLoadFailed: '人机验证组件加载失败，请刷新页面或检查网络。',
      capInitial: '点击完成人机验证',
      capVerifying: '验证中…',
      capSolved: '验证通过',
      capError: '验证失败，请重试',
      registerTitle: '注册账号',
      registerSub: '注册后需要完成邮箱验证才能登录。注册即表示你的用户名、邮箱与密码哈希保存在本站账号库。注册默认不带头像（使用本地生成的首字母头像，不上传数据）；可后续在个人中心主动选择图片更换头像，图片会先在当前浏览器本地压缩（不超过 256×256、64KB）再上传，服务端完整解码校验并统一重编码为 256×256 JPEG（不超过 64KB，不含 EXIF 与尾随数据）后静态保存在本站账号库（非端到端加密），可随时恢复默认；更换头像、恢复默认头像、退出登录（清理本机缓存）或注销账号时，服务端图片与本机缓存按对应规则删除，数据导出包含头像。可随时在个人中心导出或注销。',
      username: '用户名',
      usernameHint: '2–24 位字母、数字、下划线或连字符',
      email: '邮箱',
      passwordHint: '8–128 位，至少包含字母、数字、符号中的两类',
      confirmPassword: '确认密码',
      passwordMismatch: '两次输入的密码不一致',
      invite: '邀请码',
      inviteHint: '当前为邀请制注册，请填写站点提供的邀请码。',
      submitRegister: '提交注册',
      submitting: '提交中…',
      haveAccount: '已有账号？',
      loginLink: '去登录',
      mailNotConfigured: '邮件服务尚未配置，当前无法注册或找回密码。',
      registerDoneTitle: '验证邮件已发送',
      registerDoneBody: '请查收发送至 {email} 的验证邮件，点击邮件中的链接完成验证。链接 30 分钟内有效。',
      resend: '重新发送验证邮件',
      resending: '发送中…',
      resendDone: '如果该邮箱存在待验证账号，验证邮件已重新发送。',
      verifyPendingTitle: '等待邮箱验证',
      verifyPendingBody: '请打开发送至 {email} 的邮件并点击验证链接完成注册。',
      verifyingTitle: '正在验证邮箱',
      verifyingBody: '请稍候…',
      verifySuccess: '邮箱已验证，欢迎使用。',
      verifyFailed: '验证链接无效或已过期，请重新登录并申请重发验证邮件。',
      twofaTitle: '二次验证',
      twofaSub: '输入认证器中的 6 位动态码，或使用一枚恢复码。',
      twofaCode: '动态码或恢复码',
      verify: '验证',
      verifying: '验证中…',
      backToLogin: '返回登录',
      twofaExpired: '二次验证已过期，请重新登录。',
      forgotTitle: '找回密码',
      forgotSub: '输入注册邮箱，我们会发送重置链接（30 分钟内有效）。',
      sendReset: '发送重置邮件',
      forgotSent: '如果该邮箱已注册，我们已发送重置邮件，请查收。',
      resetTitle: '重置密码',
      resetSub: '设置新的登录密码。重置后所有已登录设备会被退出。',
      newPassword: '新密码',
      resetSubmit: '重置密码',
      resetDone: '密码已重置，请使用新密码登录。',
      changeEmailConfirmTitle: '确认更换邮箱',
      changeEmailConfirmSub: '确认后账号邮箱将更新为新邮箱，所有旧会话会被退出登录。',
      confirmChange: '确认更换邮箱',
      confirming: '确认中…',
      changeEmailDone: '邮箱已更换，请使用新邮箱重新登录。',
      greeting: '你好，{username}',
      greetingSub: '在这里管理账号安全与你绑定的设备。',
      logout: '退出登录',
      loggingOut: '退出中…',
      accountInfo: '账号信息',
      avatar: '头像',
      avatarHint: '支持 JPG、PNG、WebP，图片会在本机自动居中裁剪并压缩为 256×256、不超过 64KB，服务端校验并重编码为 JPEG 保存。',
      avatarChange: '更换头像',
      avatarReset: '恢复默认',
      avatarResetConfirm: '确定恢复默认头像吗？自定义头像会被删除。',
      avatarUploading: '处理中…',
      avatarUpdated: '头像已更新。',
      avatarResetDone: '已恢复默认头像。',
      avatarInputTooLarge: '所选图片超过 10MB，请换一张更小的图片。',
      avatarInputType: '仅支持 JPG、PNG 或 WebP 图片。',
      avatarReadFailed: '无法读取这张图片，请换一张后重试。',
      avatarJumpHint: '查看头像设置',
      usernameLabel: '用户名',
      emailLabel: '邮箱',
      createdAt: '注册时间',
      verified: '邮箱已验证',
      twofaStatus: '二步验证',
      enabled: '已开启',
      disabled: '未开启',
      security: '安全设置',
      changePassword: '修改密码',
      currentPassword: '当前密码',
      savePassword: '保存新密码',
      passwordChanged: '密码已修改，其他设备已退出登录。',
      twofa: '二步验证（TOTP）',
      twofaSetupHint: '使用认证器 App 扫描二维码或手动输入密钥，然后输入 6 位动态码完成启用。',
      totpSecret: '手动输入密钥：',
      totpQrAlt: '二步验证二维码',
      enableTotp: '启用二步验证',
      cancel: '取消',
      totpEnabledDone: '二步验证已启用，请妥善保存恢复码。',
      recoveryTitle: '请立即保存恢复码',
      recoveryHint: '以下 8 枚一次性恢复码只显示这一次。忘记动态码或更换认证器时，每枚恢复码可使用一次。',
      copyCodes: '复制恢复码',
      copied: '已复制',
      savedCodes: '我已保存，关闭',
      disableTotpHint: '输入当前密码以关闭二步验证。',
      recoveryRecoverTitle: '找回恢复码',
      recoveryRecoverHint: '输入认证器当前 6 位动态码；验证通过后旧恢复码全部作废，并重新生成 8 枚新恢复码（仅显示一次）。',
      totpRecoverCodeLabel: '认证器动态码（6 位）',
      recoveryRecoverBtn: '找回恢复码',
      recoveryCodesRegeneratedDone: '恢复码已重新生成，请立即保存。',
      confirmDisable: '关闭二步验证',
      totpDisabledDone: '二步验证已关闭。',
      changeEmail: '更换邮箱',
      changeEmailHint: '确认邮件会发送至新邮箱；确认前仍可使用旧邮箱登录。开启二步验证时需填写动态码或恢复码。',
      newEmail: '新邮箱',
      totpOrRecovery: '动态码或恢复码',
      requestChange: '发送确认邮件',
      changeRequested: '确认邮件已发送至新邮箱，请在 30 分钟内查收并确认。',
      devices: '已绑定设备',
      devicesSub: '这里展示你账号下已绑定设备的状态与最新快照；可在 Android 应用内登录账号并绑定本机。',
      noDevices: '暂未绑定设备',
      noDevicesHint: '网页端不提供直接添加设备；请在 Android 应用内登录账号后绑定本机。',
      alias: '备注名',
      aliasPlaceholder: '给这台设备起个名字（留空则使用设备名）',
      saveAlias: '保存备注',
      aliasSaved: '设备备注已保存。',
      unbind: '解除绑定',
      unbindConfirm: '确定要解除绑定这台设备吗？解绑后该设备的状态将不再显示在此账号中。',
      unbound: '设备已解除绑定。',
      online: '在线',
      offline: '离线',
      unknown: '未知',
      lastSeen: '最近在线：{time}',
      neverSeen: '暂无在线记录',
      snapshot: '最新状态',
      snapshotEmpty: '尚未收到状态上报。',
      reportIntervalLabel: '上报频率',
      reportIntervalUnitSec: '秒',
      reportIntervalUnitMin: '分钟',
      reportIntervalApply: '应用',
      reportIntervalHint: '可设 30 秒至 60 分钟；改频后手机在下次上报或快捷轮询（约 30 秒内）同步新频率。',
      reportIntervalHintHidden: '「允许查看设备状态」已关闭，手机暂停上报；开启后才按此间隔上报。',
      reportIntervalSaved: '上报频率已保存，等待手机下次上报同步',
      refreshNow: '立即刷新',
      refreshing: '刷新中…',
      snapshotRefreshedAt: '已于 {time} 拉取最新快照',
      updatedAt: '更新于 {time}',
      twofaDesc: '开启后，登录与敏感操作需额外输入验证器动态码。',
      snapModel: '型号',
      snapBrand: '品牌',
      snapManufacturer: '厂商',
      snapOsVersion: '系统版本',
      snapNetwork: '网络',
      snapNetworkValidated: '网络可用',
      snapNetworkMetered: '按流量计费',
      snapNetworkDown: '下行带宽',
      snapNetworkUp: '上行带宽',
      snapCellularDbm: '蜂窝信号强度',
      snapCellularLevel: '蜂窝信号格数',
      snapWifiRssi: 'Wi-Fi 信号强度',
      snapBattery: '电量',
      snapCharging: '正在充电',
      snapChargingState: '充电状态',
      snapBatteryTemp: '电池温度',
      snapStorage: '存储空间',
      snapStorageTotal: '总存储',
      snapStorageFree: '可用存储',
      snapMemory: '内存',
      snapMemoryTotal: '总内存',
      snapMemoryAvailable: '可用内存',
      snapBrightness: '屏幕亮度',
      snapUptime: '已运行时长',
      snapCapturedAt: '采集时间',
      snapOnlineState: '在线状态',
      snapYes: '是',
      snapNo: '否',
      snapStateCharging: '充电中',
      snapStateFull: '已充满',
      snapStateNotCharging: '未充电',
      snapStateDischarging: '放电中',
      snapNetWifi: 'Wi-Fi',
      snapNetCellular: '蜂窝数据',
      snapNetVpn: 'VPN',
      snapNetEthernet: '以太网',
      snapNetNone: '未联网',
      snapNetOther: '其他网络',
      snapModeAuto: '自动',
      snapModeManual: '手动',
      snapOsWithSdk: 'Android {version}（API {sdk}）',
      snapOsOnly: 'Android {version}',
      snapSdkOnly: 'Android SDK {sdk}',
      snapUptimeDhms: '{d} 天 {h} 小时 {m} 分',
      snapUptimeHm: '{h} 小时 {m} 分',
      snapUptimeM: '{m} 分钟',
      snapStorageCombined: '已用 {used} GB / 共 {total} GB',
      snapMemoryCombined: '可用 {avail} GB / 共 {total} GB',
      snapBrightnessCombined: '{pct}%（{mode}）',
      archiveEmailCodePlaceholder: '6 位验证码',
      archiveTotpCodePlaceholder: '动态码或恢复码',
      registeredName: '设备名',
      addressCode: '地址码',
      boundAt: '绑定时间',
      statusVisible: '状态可见',
      exportData: '导出账号数据',
      exportHint: '导出账号基本信息、已绑定设备列表与最近必要审计事件（JSON）；需验证当前密码，已启用二步验证时还需动态码或恢复码。',
      exportButton: '导出数据',
      exporting: '正在导出…',
      exportDone: '账号数据已开始下载。',
      deleteAccount: '注销账号',
      deleteHint: '注销后将立即退出全部会话、解除全部设备绑定并清理账号数据（不可恢复）。设备自身的通知转发、配对与授权不受影响。需验证当前密码；已启用二步验证时还需动态码或恢复码，并输入用户名确认。',
      deleteConfirmLabel: '输入用户名确认注销',
      deleteConfirmPlaceholder: '请输入当前用户名',
      deleteButton: '永久注销账号',
      deleting: '正在注销…',
      deleteDialog: '确定要永久注销这个账号吗？此操作不可恢复。',
      accountDeletedDone: '账号已注销，全部会话已退出。',
      sessionExpired: '登录状态已失效，请重新登录。',
      captchaRequired: '请输入人机验证后重试。',
      archiveTitle: '网页只读收信（托管归档）',
      archivePrivacyHint: '归档由服务端加密存储并可解密读取（不是设备端到端加密），仅保留 {days} 天；网页只读，不能回复或远程控制。',
      archiveEmpty: '暂无归档记录。',
      archiveLockedHint: '完成邮箱验证码或二步验证后可只读查看归档；解锁有效期可选 5 分钟至 24 小时。',
      archiveUnlock: '解锁查看',
      archiveSendCode: '发送邮箱验证码',
      archiveCode: '邮箱验证码',
      archiveCodeSent: '验证码已发送，请查收邮箱（10 分钟内有效）。',
      archiveUnlocked: '已解锁',
      archiveUnlockedNotice: '已解锁，可只读查看归档。',
      archiveUnlockExpired: '解锁已过期，请重新验证解锁。',
      archiveTimeLeftLabel: '剩余解锁有效期',
      archiveExpiresAtLabel: '到期时间',
      archiveRefreshedCount: '已刷新，共 {count} 条归档。',
      archiveRefreshedEmpty: '已刷新，暂无归档记录。',
      archiveTtlLabel: '解锁有效期',
      archiveTtlUnitMin: '分钟',
      archiveTtlUnitHour: '小时',
      archiveTtlHint: '解锁有效期可设 5 分钟至 24 小时（最长 1440 分钟）；到期后需重新验证解锁。',
      archiveLock: '重新锁定',
      archiveDelete: '删除',
      archiveDeleteConfirm: '确定删除这条归档吗？删除后不可恢复。',
      archiveDeleted: '归档已删除。',
      archiveNoMail: '邮件服务未配置，请使用二步验证解锁。',
      archiveTotpUnlock: '使用二步验证解锁',
      archiveDeviceOff: '尚未有设备开启归档上报；请在 Android 账号页开启后重新绑定。',
      archiveDeviceMeta: '{app} · {device} · {time}',
      archiveBodyEmpty: '（无正文）',
      trustedBadge: '可信设备',
      trustMakeButton: '设为可信设备',
      trustRemoveButton: '取消可信',
      trustHintEnable: '首台可信设备验证当前密码（及已开启的 TOTP）即可开通；账号已有可信设备时，还需在已有可信手机上批准本次申请。开通不能绕过幻念配对。',
      trustHintRemove: '验证当前密码（及已开启的 TOTP）后取消；若取消后仍有其他可信设备，还需由其他可信手机批准。最后一台可信设备可凭密码直接取消。',
      trustSubmit: '验证并提交',
      trustSaved: '可信设备状态已更新。',
      trustedWaiting: '等待可信设备确认：{summary}。请在已开启可信设备的手机上批准（每 2 秒自动检查）。',
      trustedRejected: '可信设备已拒绝该操作。',
      trustedExpired: '可信设备确认已过期，请重试。',
      trustedTimeout: '等待可信设备确认超时，请重试。',
      quickTitle: '同账号快捷发信 / 快捷 L1',
      quickHint: '账号只选择发送端与目标端；真正发消息由发送端设备签名走幻念通道。发送端与目标必须已完成幻念配对授权（目标在配对中允许发送端）；快捷 L1 还要求目标开启「同账号快捷 L1」开关（以及目标本机的远程执行权限）。仅支持纯文本与只读 L1，L2/L3 不在网页提供。',
      quickNeedDevices: '至少需要绑定两台设备才能发起。',
      quickSender: '发送端设备',
      quickTarget: '目标端设备',
      quickKind: '类型',
      quickKindMessage: '纯文本通知',
      quickKindL1: '只读 L1 状态查询',
      quickText: '消息内容',
      quickItem: 'L1 查询项',
      quickSubmit: '发起请求',
      quickSent: '请求已创建，发送端设备将轮询执行。',
      quickRefresh: '刷新列表',
      quickNoRequests: '暂无快捷请求。',
      quickResult: '结果',
      quickErrorCode: '错误码',
      quickStatusPending: '等待发送端',
      quickStatusDispatched: '已派发',
      quickStatusCompleted: '已完成',
      quickStatusFailed: '失败',
    },
    en: {
      brand: 'NoticeTransmit',
      home: 'Back to home',
      footer: 'Accounts are an optional, off-by-default feature for managing bound devices and viewing status. Account data stays in the independent account database of this site and is not shared with other sites or instances; transactional emails go through the SMTP service configured for this site. Avatars are optional: the default is an initial-based avatar generated locally, with no data uploaded. Only when you actively choose an image to change the avatar is it first compressed locally on your device or in the current browser (at most 256×256, 64KB), then uploaded; the server fully decodes and validates it and re-encodes it to a normalized 256×256 JPEG (at most 64KB, with EXIF and trailing data stripped) before storing it statically in the account database of the currently selected site (not end-to-end encrypted) for display across your own devices; data is not shared across sites. Changing the avatar, resetting to default, signing out (clears the local cache) or deleting the account deletes the server-side image and local cache under the matching rules; data export includes the avatar. You can export your data or delete your account in the personal center.',
      loading: 'Loading…',
      loadFailed: 'Failed to load. Check your connection and try again.',
      retry: 'Retry',
      error: 'Something went wrong. Please try again.',
      retryAfter: ' (retry in {n}s)',
      loginTitle: 'Sign in',
      loginSub: 'Sign in with your email or username to manage bound devices and security settings.',
      identifier: 'Email or username',
      identifierPlaceholder: 'name@example.com or username',
      password: 'Password',
      login: 'Sign in',
      loggingIn: 'Signing in…',
      noAccount: 'No account yet?',
      registerLink: 'Create an account',
      registerClosed: 'Registration is closed on this site',
      forgotLink: 'Forgot password?',
      captchaLoginHint: 'Complete the human verification above, then sign in.',
      captchaHint: 'Complete the human verification above.',
      captchaMisconfigured: 'Human verification is not configured correctly on this site. Please contact the site administrator.',
      captchaLoadFailed: 'Failed to load the verification widget. Refresh the page or check your connection.',
      capInitial: 'Verify you are human',
      capVerifying: 'Verifying…',
      capSolved: 'Verified',
      capError: 'Verification failed, please retry',
      registerTitle: 'Create an account',
      registerSub: 'You need to verify your email before signing in. Registering stores your username, email and password hash in the account database of this site. No avatar is set by default (an initial-based avatar is generated locally and no data is uploaded); you can later choose an image in the personal center to change the avatar — it is first compressed locally in the current browser (at most 256×256, 64KB), then uploaded; the server fully decodes and validates it and re-encodes it to a normalized 256×256 JPEG (at most 64KB, with EXIF and trailing data stripped) before storing it statically in this site\'s account database (not end-to-end encrypted), and can be reset to default at any time. Changing the avatar, resetting to default, signing out (clears the local cache) or deleting the account deletes the server-side image and local cache under the matching rules; data export includes the avatar. You can export or delete your data in the personal center at any time.',
      username: 'Username',
      usernameHint: '2–24 letters, digits, underscores or hyphens',
      email: 'Email',
      passwordHint: '8–128 characters, at least two of letters, digits and symbols',
      confirmPassword: 'Confirm password',
      passwordMismatch: 'The passwords do not match',
      invite: 'Invite code',
      inviteHint: 'Registration is invite-only on this site. Enter the invite code you received.',
      submitRegister: 'Create account',
      submitting: 'Submitting…',
      haveAccount: 'Already have an account?',
      loginLink: 'Sign in',
      mailNotConfigured: 'Email service is not configured, so registration and password recovery are unavailable.',
      registerDoneTitle: 'Verification email sent',
      registerDoneBody: 'Check the verification email sent to {email} and click the link inside. The link is valid for 30 minutes.',
      resend: 'Resend verification email',
      resending: 'Sending…',
      resendDone: 'If that email belongs to a pending account, a verification email has been sent.',
      verifyPendingTitle: 'Verify your email',
      verifyPendingBody: 'Open the email sent to {email} and click the verification link to finish registration.',
      verifyingTitle: 'Verifying your email',
      verifyingBody: 'Please wait…',
      verifySuccess: 'Email verified. Welcome!',
      verifyFailed: 'The verification link is invalid or expired. Sign in and request a new email.',
      twofaTitle: 'Two-factor verification',
      twofaSub: 'Enter the 6-digit code from your authenticator app, or use a recovery code.',
      twofaCode: 'Code or recovery code',
      verify: 'Verify',
      verifying: 'Verifying…',
      backToLogin: 'Back to sign in',
      twofaExpired: 'The verification has expired. Please sign in again.',
      forgotTitle: 'Forgot password',
      forgotSub: 'Enter your registered email and we will send a reset link (valid for 30 minutes).',
      sendReset: 'Send reset email',
      forgotSent: 'If that email is registered, a reset email has been sent.',
      resetTitle: 'Reset password',
      resetSub: 'Set a new password. All signed-in sessions will be revoked.',
      newPassword: 'New password',
      resetSubmit: 'Reset password',
      resetDone: 'Password reset. Sign in with your new password.',
      changeEmailConfirmTitle: 'Confirm email change',
      changeEmailConfirmSub: 'After confirmation, your account email will change and all old sessions will be signed out.',
      confirmChange: 'Confirm email change',
      confirming: 'Confirming…',
      changeEmailDone: 'Email changed. Please sign in with the new email.',
      greeting: 'Hello, {username}',
      greetingSub: 'Manage your account security and bound devices here.',
      logout: 'Sign out',
      loggingOut: 'Signing out…',
      accountInfo: 'Account',
      avatar: 'Avatar',
      avatarHint: 'JPG, PNG or WebP. Images are center-cropped and compressed on this device to 256×256, at most 64KB; the server validates and re-encodes them to JPEG.',
      avatarChange: 'Change avatar',
      avatarReset: 'Reset to default',
      avatarResetConfirm: 'Reset to the default avatar? Your custom avatar will be deleted.',
      avatarUploading: 'Processing…',
      avatarUpdated: 'Avatar updated.',
      avatarResetDone: 'Default avatar restored.',
      avatarInputTooLarge: 'The selected image is larger than 10MB. Choose a smaller image.',
      avatarInputType: 'Only JPG, PNG or WebP images are supported.',
      avatarReadFailed: 'Could not read this image. Try another one.',
      avatarJumpHint: 'Go to avatar settings',
      usernameLabel: 'Username',
      emailLabel: 'Email',
      createdAt: 'Joined',
      verified: 'Email verified',
      twofaStatus: 'Two-factor auth',
      enabled: 'Enabled',
      disabled: 'Disabled',
      security: 'Security',
      changePassword: 'Change password',
      currentPassword: 'Current password',
      savePassword: 'Save new password',
      passwordChanged: 'Password changed. Other sessions have been signed out.',
      twofa: 'Two-factor authentication (TOTP)',
      twofaSetupHint: 'Scan the QR code or enter the secret in your authenticator app, then enter the 6-digit code to enable.',
      totpSecret: 'Manual secret: ',
      totpQrAlt: 'Two-factor QR code',
      enableTotp: 'Enable two-factor auth',
      cancel: 'Cancel',
      totpEnabledDone: 'Two-factor authentication enabled. Save your recovery codes.',
      recoveryTitle: 'Save your recovery codes now',
      recoveryHint: 'These 8 one-time codes are shown only once. Use one if you lose your authenticator.',
      copyCodes: 'Copy codes',
      copied: 'Copied',
      savedCodes: 'I have saved them',
      disableTotpHint: 'Enter your current password to disable two-factor authentication.',
      recoveryRecoverTitle: 'Recover recovery codes',
      recoveryRecoverHint: 'Enter the current 6-digit code from your authenticator. After verification, all old recovery codes are invalidated and 8 new codes are generated (shown only once).',
      totpRecoverCodeLabel: 'Authenticator code (6 digits)',
      recoveryRecoverBtn: 'Recover recovery codes',
      recoveryCodesRegeneratedDone: 'Recovery codes regenerated. Save them now.',
      confirmDisable: 'Disable two-factor auth',
      totpDisabledDone: 'Two-factor authentication disabled.',
      changeEmail: 'Change email',
      changeEmailHint: 'A confirmation email will be sent to the new address. The old email still works until confirmed. If two-factor auth is on, enter a code or recovery code.',
      newEmail: 'New email',
      totpOrRecovery: 'Code or recovery code',
      requestChange: 'Send confirmation email',
      changeRequested: 'Confirmation email sent to the new address. Confirm it within 30 minutes.',
      devices: 'Bound devices',
      devicesSub: 'Bound devices and their latest status snapshots. Sign in inside the Android app to bind this device.',
      noDevices: 'No bound devices',
      noDevicesHint: 'Devices cannot be added directly from the website; sign in and bind this device inside the Android app.',
      alias: 'Alias',
      aliasPlaceholder: 'Give this device a name (empty uses device name)',
      saveAlias: 'Save alias',
      aliasSaved: 'Device alias saved.',
      unbind: 'Unbind',
      unbindConfirm: 'Unbind this device? Its status will no longer appear in this account.',
      unbound: 'Device unbound.',
      online: 'Online',
      offline: 'Offline',
      unknown: 'Unknown',
      lastSeen: 'Last seen: {time}',
      neverSeen: 'No presence record',
      snapshot: 'Latest status',
      snapshotEmpty: 'No status report received yet.',
      reportIntervalLabel: 'Report interval',
      reportIntervalUnitSec: 'sec',
      reportIntervalUnitMin: 'min',
      reportIntervalApply: 'Apply',
      reportIntervalHint: '30 sec to 60 min. The phone picks up changes on its next report or poll (within ~30 sec).',
      reportIntervalHintHidden: 'Status visibility is off. The phone resumes reporting at this interval once enabled.',
      reportIntervalSaved: 'Interval saved; applies after the phone’s next report or poll',
      refreshNow: 'Refresh now',
      refreshing: 'Refreshing…',
      snapshotRefreshedAt: 'Fetched at {time}',
      updatedAt: 'Updated {time}',
      twofaDesc: 'After enabling, sign-in and sensitive actions require an authenticator code.',
      snapModel: 'Model',
      snapBrand: 'Brand',
      snapManufacturer: 'Manufacturer',
      snapOsVersion: 'System version',
      snapNetwork: 'Network',
      snapNetworkValidated: 'Internet reachable',
      snapNetworkMetered: 'Metered connection',
      snapNetworkDown: 'Downlink bandwidth',
      snapNetworkUp: 'Uplink bandwidth',
      snapCellularDbm: 'Cellular signal',
      snapCellularLevel: 'Signal level',
      snapWifiRssi: 'Wi-Fi signal',
      snapBattery: 'Battery',
      snapCharging: 'Charging',
      snapChargingState: 'Charging status',
      snapBatteryTemp: 'Battery temperature',
      snapStorage: 'Storage',
      snapStorageTotal: 'Total storage',
      snapStorageFree: 'Free storage',
      snapMemory: 'Memory',
      snapMemoryTotal: 'Total memory',
      snapMemoryAvailable: 'Available memory',
      snapBrightness: 'Screen brightness',
      snapUptime: 'Uptime',
      snapCapturedAt: 'Captured at',
      snapOnlineState: 'Status',
      snapYes: 'Yes',
      snapNo: 'No',
      snapStateCharging: 'Charging',
      snapStateFull: 'Full',
      snapStateNotCharging: 'Not charging',
      snapStateDischarging: 'Discharging',
      snapNetWifi: 'Wi-Fi',
      snapNetCellular: 'Cellular',
      snapNetVpn: 'VPN',
      snapNetEthernet: 'Ethernet',
      snapNetNone: 'Offline',
      snapNetOther: 'Other network',
      snapModeAuto: 'auto',
      snapModeManual: 'manual',
      snapOsWithSdk: 'Android {version} (API {sdk})',
      snapOsOnly: 'Android {version}',
      snapSdkOnly: 'Android SDK {sdk}',
      snapUptimeDhms: '{d} d {h} h {m} m',
      snapUptimeHm: '{h} h {m} m',
      snapUptimeM: '{m} min',
      snapStorageCombined: '{used} GB used of {total} GB',
      snapMemoryCombined: '{avail} GB free of {total} GB',
      snapBrightnessCombined: '{pct}% ({mode})',
      archiveEmailCodePlaceholder: '6-digit code',
      archiveTotpCodePlaceholder: 'Auth code or recovery code',
      registeredName: 'Device name',
      addressCode: 'Address code',
      boundAt: 'Bound at',
      statusVisible: 'Status visible',
      exportData: 'Export account data',
      exportHint: 'Download account info, bound devices and recent essential audit events as JSON. Requires your current password and, if two-factor auth is on, a code or recovery code.',
      exportButton: 'Export data',
      exporting: 'Exporting…',
      exportDone: 'Account data download started.',
      deleteAccount: 'Delete account',
      deleteHint: 'Deleting signs out all sessions, unbinds all devices and removes account data permanently. Device forwarding, pairing and grants are unaffected. Requires your current password, a code or recovery code if two-factor auth is on, and typing your username to confirm.',
      deleteConfirmLabel: 'Type your username to confirm',
      deleteConfirmPlaceholder: 'Enter your username',
      deleteButton: 'Delete account permanently',
      deleting: 'Deleting…',
      deleteDialog: 'Permanently delete this account? This cannot be undone.',
      accountDeletedDone: 'Account deleted. All sessions have been signed out.',
      sessionExpired: 'Your session has expired. Please sign in again.',
      captchaRequired: 'Complete human verification and try again.',
      archiveTitle: 'Read-only web inbox (hosted archive)',
      archivePrivacyHint: 'Archives are encrypted at rest but decryptable by the server (not end-to-end encrypted) and kept for {days} days. The website is read-only: no replies or remote control.',
      archiveEmpty: 'No archived notifications yet.',
      archiveLockedHint: 'Unlock with an email code or two-factor code to view archives read-only; choose an unlock duration from 5 minutes to 24 hours.',
      archiveUnlock: 'Unlock',
      archiveSendCode: 'Send email code',
      archiveCode: 'Email code',
      archiveCodeSent: 'Code sent. Check your email (valid for 10 minutes).',
      archiveUnlocked: 'Unlocked',
      archiveUnlockedNotice: 'Unlocked. You can now view archives read-only.',
      archiveUnlockExpired: 'Unlock expired. Please verify again.',
      archiveTimeLeftLabel: 'Unlock time left',
      archiveExpiresAtLabel: 'Expires at',
      archiveRefreshedCount: 'Refreshed: {count} archive items.',
      archiveRefreshedEmpty: 'Refreshed: no archive records yet.',
      archiveTtlLabel: 'Unlock duration',
      archiveTtlUnitMin: 'min',
      archiveTtlUnitHour: 'hours',
      archiveTtlHint: 'Choose an unlock duration from 5 minutes to 24 hours (1440 minutes max); you will need to verify again after it expires.',
      archiveLock: 'Lock again',
      archiveDelete: 'Delete',
      archiveDeleteConfirm: 'Delete this archive item? This cannot be undone.',
      archiveDeleted: 'Archive item deleted.',
      archiveNoMail: 'Email service is not configured. Use two-factor unlock.',
      archiveTotpUnlock: 'Unlock with two-factor code',
      archiveDeviceOff: 'No device has archive upload enabled. Enable it on the Android account page and rebind.',
      archiveDeviceMeta: '{app} · {device} · {time}',
      archiveBodyEmpty: '(no body)',
      trustedBadge: 'Trusted device',
      trustMakeButton: 'Make trusted device',
      trustRemoveButton: 'Remove trust',
      trustHintEnable: 'For the first trusted device, verifying your current password (and TOTP if enabled) is enough. If the account already has a trusted device, it must also approve this request. Trust does not bypass Fnthink pairing.',
      trustHintRemove: 'Verify your current password (and TOTP if enabled) to remove trust. If other trusted devices remain afterwards, one of them must approve. The last trusted device can be removed with your password directly.',
      trustSubmit: 'Verify and submit',
      trustSaved: 'Trusted status updated.',
      trustedWaiting: 'Waiting for trusted-device approval: {summary}. Approve on the phone marked as trusted (checking every 2s).',
      trustedRejected: 'The trusted device rejected this action.',
      trustedExpired: 'The trusted-device confirmation expired. Please try again.',
      trustedTimeout: 'Timed out waiting for trusted-device confirmation. Please try again.',
      quickTitle: 'Same-account quick message / quick L1',
      quickHint: 'The account only selects sender and target; the sender device signs and sends through the Fnthink channel. Sender and target must already be paired in Fnthink (target grants sender). Quick L1 also requires the target\'s "Same-account quick L1" switch (and local remote-control permission on the target). Plain text and read-only L1 only; L2/L3 are not available on the website.',
      quickNeedDevices: 'Bind at least two devices to use quick requests.',
      quickSender: 'Sender device',
      quickTarget: 'Target device',
      quickKind: 'Type',
      quickKindMessage: 'Plain-text notification',
      quickKindL1: 'Read-only L1 status query',
      quickText: 'Message text',
      quickItem: 'L1 query',
      quickSubmit: 'Send request',
      quickSent: 'Request created. The sender device will pick it up.',
      quickRefresh: 'Refresh',
      quickNoRequests: 'No quick requests yet.',
      quickResult: 'Result',
      quickErrorCode: 'Error code',
      quickStatusPending: 'Waiting for sender',
      quickStatusDispatched: 'Dispatched',
      quickStatusCompleted: 'Completed',
      quickStatusFailed: 'Failed',
    },
  };

  const ERR = {
    zh: {
      invalid_request: '请求参数不完整或格式不正确',
      invalid_username: '用户名需为 2–24 位字母、数字、下划线或连字符',
      invalid_email: '邮箱格式不正确',
      weak_password: '密码需为 8–128 位，且至少包含字母、数字、符号中的两类',
      email_taken: '该邮箱已被使用',
      username_taken: '该用户名已被使用',
      registration_closed: '当前站点已关闭注册',
      invite_required: '请输入邀请码',
      invite_invalid: '邀请码不正确',
      invite_not_configured: '邀请码尚未配置，暂时无法注册',
      mail_not_configured: '邮件服务尚未配置，暂时无法发送邮件',
      mail_send_failed: '邮件发送失败，请稍后重试',
      captcha_required: '请先完成人机验证',
      captcha_invalid: '人机验证未通过，请重新验证',
      captcha_misconfigured: '人机验证服务尚未正确配置',
      invalid_token: '链接无效或已过期，请重新申请',
      invalid_credentials: '邮箱/用户名或密码错误',
      email_not_verified: '请先完成邮箱验证',
      too_many_attempts: '尝试次数过多，请稍后再试',
      invalid_2fa_code: '二步验证码或恢复码不正确',
      challenge_expired: '二步验证已过期，请重新登录',
      email_unchanged: '新邮箱与当前邮箱相同',
      cooldown: '操作过于频繁，请稍后再试',
      rate_limited: '请求过于频繁，请稍后再试',
      encryption_key_missing: '服务端加密密钥未配置或不可用',
      unauthorized: '请先登录',
      bad_origin: '请求来源校验失败',
      invalid_alias: '设备备注最多 40 个字符，且不能包含控制字符',
      invalid_address_code: '设备地址码格式不正确',
      invalid_signature: '设备签名校验失败',
      signature_expired: '设备签名时间戳无效或已过期',
      invalid_nonce: '设备请求 nonce 格式不正确',
      nonce_reused: '设备请求已被使用（nonce 重复）',
      device_bound_elsewhere: '该设备已被其他账号绑定',
      device_not_bound: '设备未绑定或已解绑',
      invalid_status: '设备状态快照格式不正确',
      invalid_confirm: '确认信息不匹配，请输入当前用户名以确认注销',
      totp_already_enabled: '二步验证已启用',
      totp_not_setup: '请先开始设置二步验证',
      totp_not_enabled: '二步验证尚未启用',
      fnthink_unavailable: '设备服务暂时不可用',
      archive_locked: '请先完成验证解锁网页收信',
      archive_not_enabled: '该设备未开启通知归档上报',
      archive_not_found: '归档记录不存在或已过期删除',
      invalid_archive: '归档内容或标识格式不正确',
      invalid_report_interval: '上报间隔需为 30 到 3600 秒之间的整数',
      invalid_archive_code: '邮箱验证码不正确或已过期',
      invalid_archive_ttl: '解锁有效期需为 5 到 1440 分钟之间的整数',
      invalid_request_type: '请求类型不支持',
      invalid_request_payload: '请求内容格式不正确',
      request_not_found: '请求不存在或已过期',
      request_expired: '请求已过期，请重新发起',
      request_already_finished: '请求已经结束，不能重复回传结果',
      target_not_authorized: '目标设备尚未在幻念配对中授权发送端（快捷 L1 还需目标开启同账号快捷 L1）',
      trust_grant_requires_password: '首个可信设备需在官网个人中心验证密码（及 TOTP）开通；请在官网本设备卡片中操作',
      trust_revoke_requires_password: '这是最后一个可信设备，取消将关闭设备确认保护；请在官网本设备卡片中验证密码后取消',
      trusted_device_required: '仅可信设备可以处理该确认请求',
      trusted_confirmation_required: '该操作需要可信设备确认',
      trusted_confirmation_pending: '等待可信设备确认',
      trusted_confirmation_rejected: '可信设备已拒绝该操作',
      trusted_confirmation_expired: '可信设备确认已过期，请重试',
      trusted_confirmation_invalid: '可信设备确认无效或已被使用',
      confirmation_not_found: '确认请求不存在',
      confirmation_not_pending: '确认请求已处理',
      invalid_decision: '确认结果不合法',
      invalid_avatar: '头像图片格式无效或已损坏',
      avatar_too_large: '头像图片不能超过 64KB，请压缩后再试',
      avatar_not_set: '尚未设置头像',
    },
    en: {
      invalid_request: 'The request is incomplete or malformed',
      invalid_username: 'Username must be 2–24 letters, digits, underscores or hyphens',
      invalid_email: 'Invalid email address',
      weak_password: 'Password must be 8–128 characters with at least two of letters, digits and symbols',
      email_taken: 'That email is already in use',
      username_taken: 'That username is already taken',
      registration_closed: 'Registration is closed on this site',
      invite_required: 'An invite code is required',
      invite_invalid: 'Invalid invite code',
      invite_not_configured: 'Invite registration is not configured yet',
      mail_not_configured: 'Email service is not configured',
      mail_send_failed: 'Failed to send email. Please try again later',
      captcha_required: 'Complete human verification first',
      captcha_invalid: 'Human verification failed. Please verify again',
      captcha_misconfigured: 'Human verification is not configured correctly',
      invalid_token: 'The link is invalid or expired. Please request a new one',
      invalid_credentials: 'Incorrect email/username or password',
      email_not_verified: 'Verify your email first',
      too_many_attempts: 'Too many attempts. Please try again later',
      invalid_2fa_code: 'Incorrect code or recovery code',
      challenge_expired: 'Verification expired. Please sign in again',
      email_unchanged: 'The new email is the same as the current one',
      cooldown: 'Too many requests. Please try again later',
      rate_limited: 'Too many requests. Please try again later',
      encryption_key_missing: 'Server encryption key is missing or unavailable',
      unauthorized: 'Please sign in first',
      bad_origin: 'Request origin check failed',
      invalid_alias: 'Alias must be at most 40 characters with no control characters',
      invalid_address_code: 'Invalid device address code',
      invalid_signature: 'Device signature verification failed',
      signature_expired: 'Device signature timestamp is invalid or expired',
      invalid_nonce: 'Invalid device request nonce',
      nonce_reused: 'This device request has already been used (duplicate nonce)',
      device_bound_elsewhere: 'This device is already bound to another account',
      device_not_bound: 'Device is not bound or has been unbound',
      invalid_status: 'Invalid device status snapshot',
      invalid_confirm: 'Confirmation does not match; enter your current username to confirm deletion',
      totp_already_enabled: 'Two-factor authentication is already enabled',
      totp_not_setup: 'Start two-factor setup first',
      totp_not_enabled: 'Two-factor authentication is not enabled',
      fnthink_unavailable: 'Device service is temporarily unavailable',
      archive_locked: 'Unlock web inbox first',
      archive_not_enabled: 'Archive upload is not enabled on this device',
      archive_not_found: 'Archive item was not found or has expired',
      invalid_archive: 'Invalid archive item identifier or payload',
      invalid_report_interval: 'Report interval must be an integer between 30 and 3600 seconds',
      invalid_archive_code: 'Incorrect or expired email code',
      invalid_archive_ttl: 'Unlock duration must be a whole number of minutes between 5 and 1440',
      invalid_request_type: 'Unsupported request type',
      invalid_request_payload: 'Invalid request payload',
      request_not_found: 'Request was not found or has expired',
      request_expired: 'Request has expired; please create a new one',
      request_already_finished: 'Request already finished; cannot report result again',
      target_not_authorized: 'Target has not authorized the sender in Fnthink pairing (quick L1 also needs quick L1 enabled on target)',
      trust_grant_requires_password: 'The first trusted device must be enabled on this website with your password (and TOTP); use this device card in the dashboard',
      trust_revoke_requires_password: 'Removing the last trusted device turns off device confirmation; verify your password on this device card on the website',
      trusted_device_required: 'Only trusted devices can handle this confirmation',
      trusted_confirmation_required: 'This action requires trusted-device confirmation',
      trusted_confirmation_pending: 'Waiting for trusted-device confirmation',
      trusted_confirmation_rejected: 'The trusted device rejected this action',
      trusted_confirmation_expired: 'The trusted-device confirmation expired. Please try again',
      trusted_confirmation_invalid: 'The trusted-device confirmation is invalid or already used',
      confirmation_not_found: 'Confirmation request not found',
      confirmation_not_pending: 'Confirmation request already handled',
      invalid_decision: 'Invalid decision',
      invalid_avatar: 'Invalid or corrupted avatar image',
      avatar_too_large: 'Avatar image must be 64KB or smaller',
      avatar_not_set: 'No avatar has been set',
    },
  };

  // ================= 状态与工具 =================
  const app = document.getElementById('app');
  const brandName = document.getElementById('brandName');
  const langToggle = document.getElementById('langToggle');
  const homeLink = document.getElementById('homeLink');
  const footerText = document.getElementById('footerText');

  function domainDefaultLang() {
    const saved = localStorage.getItem('lang');
    if (saved === 'en' || saved === 'zh') return saved;
    return /\.top$/i.test(location.hostname) ? 'en' : 'zh';
  }

  const state = {
    lang: domainDefaultLang(),
    config: null,
    me: null,
    devices: [],
    view: 'loading',
    loginCaptchaRequired: false,
    captchaToken: null,
    captchaReset: null,
    challengeToken: null,
    pendingEmail: null,
    verifyToken: null,
    resetToken: null,
    changeEmailToken: null,
    loginNotice: null,
    loginNoticeKind: 'ok',
    forgotSent: false,
    totpSetup: null,
    recoveryCodes: null,
    dashboardNotice: null,
    fatalError: null,
    archiveStatus: null,
    archiveItems: null,
    archiveLoadError: null,
    archiveCooldownUntil: 0,
    archiveTtlValue: null,
    archiveTtlUnit: 'min',
    archiveClockOffsetMs: 0,
    requests: [],
    requestsError: null,
  };
  let requestsTimer = null;
  let archiveTicker = null;
  let quickRequestsListEl = null;
  let topAvatarBtn = null;

  function sleep(ms) {
    return new Promise((resolve) => setTimeout(resolve, ms));
  }

  let uidCounter = 0;
  function uid(prefix) {
    uidCounter += 1;
    return (prefix || 'f') + uidCounter;
  }

  function t(key, vars) {
    const dict = I18N[state.lang] || I18N.zh;
    let text = Object.prototype.hasOwnProperty.call(dict, key) ? dict[key] : key;
    if (vars) {
      for (const [k, v] of Object.entries(vars)) {
        text = text.replace(new RegExp('\\{' + k + '\\}', 'g'), String(v));
      }
    }
    return text;
  }

  function h(tag, props) {
    const el = document.createElement(tag);
    if (props) {
      for (const [key, val] of Object.entries(props)) {
        if (val === null || val === undefined || val === false) continue;
        if (key === 'class') el.className = val;
        else if (key === 'text') el.textContent = val;
        else if (key === 'on') {
          for (const [evt, handler] of Object.entries(val)) el.addEventListener(evt, handler);
        } else if (key === 'dataset') Object.assign(el.dataset, val);
        else if (key === 'value' || key === 'checked' || key === 'disabled' || key === 'hidden' || key === 'selected') {
          el[key] = val;
        } else {
          el.setAttribute(key, val === true ? '' : String(val));
        }
      }
    }
    for (let i = 2; i < arguments.length; i += 1) appendChild(el, arguments[i]);
    return el;
  }

  function appendChild(parent, child) {
    if (child === null || child === undefined || child === false) return;
    if (Array.isArray(child)) {
      for (const item of child) appendChild(parent, item);
      return;
    }
    if (child instanceof Node) parent.appendChild(child);
    else parent.appendChild(document.createTextNode(String(child)));
  }

  function fmtDate(ms) {
    if (!ms) return '—';
    try {
      return new Date(ms).toLocaleString(state.lang === 'zh' ? 'zh-CN' : 'en-US', {
        year: 'numeric',
        month: '2-digit',
        day: '2-digit',
        hour: '2-digit',
        minute: '2-digit',
      });
    } catch (_) {
      return new Date(ms).toISOString();
    }
  }

  async function api(path, options) {
    const opts = options || {};
    const headers = { Accept: 'application/json' };
    if (opts.body !== undefined) headers['Content-Type'] = 'application/json';
    const res = await fetch('/api/account' + path, {
      method: opts.method || 'GET',
      credentials: 'same-origin',
      headers,
      body: opts.body !== undefined ? JSON.stringify(opts.body) : undefined,
    });
    let data = null;
    try {
      data = await res.json();
    } catch (_) {
      data = null;
    }
    if (!res.ok) {
      const err = new Error((data && data.message) || 'HTTP ' + res.status);
      err.status = res.status;
      err.code = data && data.error;
      err.data = data || {};
      throw err;
    }
    return data || {};
  }

  function errorText(err) {
    const code = err && err.code;
    const dict = ERR[state.lang] || ERR.zh;
    let base = (code && dict[code]) || (state.lang === 'en' && code ? 'Request failed (' + code + ')' : null) || (err && err.message) || t('error');
    const data = (err && err.data) || {};
    if (data.retryAfterSeconds) base += t('retryAfter', { n: data.retryAfterSeconds });
    return base;
  }

  function notice(text, kind) {
    return h('div', { class: 'notice' + (kind ? ' ' + kind : ''), text });
  }

  function field(labelText, inputEl, hintText) {
    const wrap = h('div', { class: 'field' });
    wrap.append(h('label', { for: inputEl.id, text: labelText }), inputEl);
    if (hintText) wrap.append(h('p', { class: 'hint', text: hintText }));
    return wrap;
  }

  function textInput(name, type, autocomplete, placeholder) {
    return h('input', {
      id: uid('in'),
      name,
      type: type || 'text',
      autocomplete: autocomplete || 'off',
      placeholder: placeholder || '',
      required: true,
    });
  }

  function showError(el, err) {
    el.className = 'form-error notice error';
    el.textContent = errorText(err);
    el.hidden = false;
  }

  function clearError(el) {
    el.className = 'form-error notice error';
    el.textContent = '';
    el.hidden = true;
  }

  /// 可信设备确认：敏感操作收到 428 后轮询确认状态，批准后带 confirmationId 重试一次。
  /// 等待期间在 errorBox 里显示等待说明；拒绝/过期/超时给出提示并抛已处理的错误。
  async function waitForTrustedConfirmation(confirmationId, info, errorBox) {
    errorBox.className = 'form-error notice info';
    errorBox.textContent = t('trustedWaiting', { summary: (info && info.summary) || info.action || '' });
    errorBox.hidden = false;
    const deadline = Math.min(
      Date.now() + 5 * 60 * 1000 + 5000,
      Number(info && info.expiresAt) > 0 ? Number(info.expiresAt) + 5000 : Number.MAX_SAFE_INTEGER,
    );
    while (Date.now() < deadline) {
      await sleep(2000);
      try {
        const data = await api('/confirmations/' + encodeURIComponent(confirmationId));
        const c = data.confirmation || {};
        if (c.status === 'approved') {
          clearError(errorBox);
          return true;
        }
        if (c.status === 'rejected') {
          errorBox.className = 'form-error notice error';
          errorBox.textContent = t('trustedRejected');
          return false;
        }
        if (c.status === 'expired' || c.status === 'consumed') {
          errorBox.className = 'form-error notice error';
          errorBox.textContent = t('trustedExpired');
          return false;
        }
      } catch (err) {
        if (err && err.status === 401) {
          handleAuthFailure(err);
          return false;
        }
        if (err && err.status === 404) {
          errorBox.className = 'form-error notice error';
          errorBox.textContent = errorText(err);
          return false;
        }
      }
    }
    errorBox.className = 'form-error notice error';
    errorBox.textContent = t('trustedTimeout');
    return false;
  }

  async function runWithTrustedConfirmation(requestFn, errorBox) {
    try {
      return await requestFn(null);
    } catch (err) {
      if (!err || err.code !== 'trusted_confirmation_required' || !err.data || !err.data.confirmationId) {
        throw err;
      }
      const confirmationId = err.data.confirmationId;
      const approved = await waitForTrustedConfirmation(confirmationId, err.data, errorBox);
      if (!approved) {
        err.handled = true;
        throw err;
      }
      return await requestFn(confirmationId);
    }
  }

  function setBusy(btn, busy, normalText, busyText) {
    btn.disabled = busy;
    btn.textContent = busy ? busyText : normalText;
  }

  // ================= 头像（本机裁剪与压缩） =================
  const AVATAR_MAX_INPUT_BYTES = 10 * 1024 * 1024;
  const AVATAR_MAX_BYTES = 65536;
  const AVATAR_OUTPUT_SIZE = 256;
  const AVATAR_INPUT_MIMES = ['image/jpeg', 'image/png', 'image/webp'];
  const AVATAR_TONE_COUNT = 8;

  function avatarHasImage(me) {
    if (!me) return false;
    if (me.hasAvatar !== undefined) return Boolean(me.hasAvatar);
    return Number(me.avatarVersion || 0) > 0;
  }

  function avatarInitial(username) {
    const text = String(username || '').trim();
    return (text ? text.slice(0, 1) : '?').toUpperCase();
  }

  function avatarToneIndex(username) {
    let sum = 0;
    for (const ch of String(username || '')) {
      sum = (sum * 31 + (ch.codePointAt(0) || 0)) >>> 0;
    }
    return sum % AVATAR_TONE_COUNT;
  }

  function computeSquareCrop(srcWidth, srcHeight) {
    const w = Number(srcWidth) || 0;
    const h = Number(srcHeight) || 0;
    const side = Math.max(0, Math.min(w, h));
    return {
      sx: Math.floor((w - side) / 2),
      sy: Math.floor((h - side) / 2),
      side,
      targetSize: AVATAR_OUTPUT_SIZE,
    };
  }

  function extractBase64FromDataUrl(dataUrl) {
    const raw = String(dataUrl || '');
    const comma = raw.indexOf(',');
    if (comma < 0) return '';
    return raw.slice(comma + 1).trim();
  }

  function base64DecodedBytes(value) {
    const clean = String(value || '').replace(/\s+/g, '');
    if (!clean) return 0;
    const padding = clean.endsWith('==') ? 2 : clean.endsWith('=') ? 1 : 0;
    return Math.max(0, Math.floor((clean.length * 3) / 4) - padding);
  }

  function avatarQualitySteps() {
    return [0.85, 0.75, 0.65];
  }

  function selectAvatarJpeg(canvas, maxBytes) {
    const limit = Number(maxBytes) > 0 ? Number(maxBytes) : AVATAR_MAX_BYTES;
    let last = null;
    for (const quality of avatarQualitySteps()) {
      const dataUrl = String(canvas.toDataURL('image/jpeg', quality) || '');
      const base64 = extractBase64FromDataUrl(dataUrl);
      const bytes = base64DecodedBytes(base64);
      last = { dataUrl, base64, bytes, quality };
      if (base64 && bytes > 0 && bytes <= limit) return last;
    }
    return last;
  }

  function avatarClientError(key) {
    return new Error(t(key));
  }

  async function decodeAvatarSource(file) {
    if (typeof createImageBitmap === 'function') {
      try {
        const bitmap = await createImageBitmap(file);
        if (bitmap) {
          return {
            source: bitmap,
            width: Number(bitmap.width) || 0,
            height: Number(bitmap.height) || 0,
            cleanup: () => {
              if (typeof bitmap.close === 'function') bitmap.close();
            },
          };
        }
      } catch (_) {
        /* createImageBitmap 不可用或解码失败时回退到 FileReader + Image */
      }
    }
    if (typeof FileReader !== 'function' || typeof Image !== 'function') {
      throw avatarClientError('avatarReadFailed');
    }
    return await new Promise((resolve, reject) => {
      const reader = new FileReader();
      reader.onload = () => {
        const img = new Image();
        img.onload = () => {
          resolve({
            source: img,
            width: Number(img.naturalWidth || img.width) || 0,
            height: Number(img.naturalHeight || img.height) || 0,
            cleanup: () => {},
          });
        };
        img.onerror = () => reject(avatarClientError('avatarReadFailed'));
        img.src = String(reader.result || '');
      };
      reader.onerror = () => reject(avatarClientError('avatarReadFailed'));
      reader.readAsDataURL(file);
    });
  }

  async function compressAvatarFile(file) {
    const type = String((file && file.type) || '').toLowerCase();
    if (!AVATAR_INPUT_MIMES.includes(type)) throw avatarClientError('avatarInputType');
    if (Number((file && file.size) || 0) > AVATAR_MAX_INPUT_BYTES) {
      throw avatarClientError('avatarInputTooLarge');
    }
    const decoded = await decodeAvatarSource(file);
    try {
      const crop = computeSquareCrop(decoded.width, decoded.height);
      if (!(crop.side > 0)) throw avatarClientError('avatarReadFailed');
      const canvas = document.createElement('canvas');
      canvas.width = AVATAR_OUTPUT_SIZE;
      canvas.height = AVATAR_OUTPUT_SIZE;
      const ctx = typeof canvas.getContext === 'function' ? canvas.getContext('2d') : null;
      if (!ctx) throw avatarClientError('avatarReadFailed');
      ctx.fillStyle = '#ffffff';
      ctx.fillRect(0, 0, AVATAR_OUTPUT_SIZE, AVATAR_OUTPUT_SIZE);
      ctx.drawImage(
        decoded.source,
        crop.sx,
        crop.sy,
        crop.side,
        crop.side,
        0,
        0,
        crop.targetSize,
        crop.targetSize,
      );
      const picked = selectAvatarJpeg(canvas, AVATAR_MAX_BYTES);
      if (!picked || !picked.base64 || picked.bytes <= 0) {
        throw avatarClientError('avatarReadFailed');
      }
      if (picked.bytes > AVATAR_MAX_BYTES) {
        const err = new Error(t('avatar_too_large'));
        err.code = 'avatar_too_large';
        throw err;
      }
      return {
        imageBase64: picked.base64,
        mime: 'image/jpeg',
        quality: picked.quality,
        bytes: picked.bytes,
      };
    } finally {
      if (decoded.cleanup) {
        try {
          decoded.cleanup();
        } catch (_) {
          /* 忽略关闭失败 */
        }
      }
    }
  }

  function buildAvatar(size, onMissing) {
    const me = state.me || {};
    const wrap = h('span', { class: 'avatar avatar-' + size });
    const fallback = () => {
      wrap.textContent = '';
      wrap.append(
        h('span', {
          class: 'avatar-fallback avatar-tone-' + avatarToneIndex(me.username),
          text: avatarInitial(me.username),
        }),
      );
      if (typeof onMissing === 'function') onMissing();
    };
    if (avatarHasImage(me)) {
      const version = Number(me.avatarVersion || 0);
      const img = h('img', {
        class: 'avatar-img',
        src: '/api/account/me/avatar?v=' + encodeURIComponent(String(version)),
        alt: '',
      });
      img.addEventListener('error', fallback);
      wrap.append(img);
    } else {
      fallback();
    }
    return wrap;
  }

  function scrollToAvatarRow() {
    const row = document.getElementById('accountAvatarRow');
    if (row && typeof row.scrollIntoView === 'function') {
      row.scrollIntoView({ behavior: 'smooth', block: 'center' });
    }
  }

  function ensureTopAvatar() {
    if (topAvatarBtn && topAvatarBtn.parentNode) return topAvatarBtn;
    if (!langToggle || !langToggle.parentNode) return null;
    const btn = document.createElement('button');
    btn.id = 'topAvatar';
    btn.type = 'button';
    btn.className = 'top-avatar-btn';
    btn.hidden = true;
    btn.addEventListener('click', scrollToAvatarRow);
    langToggle.parentNode.insertBefore(btn, langToggle);
    topAvatarBtn = btn;
    return btn;
  }

  function renderTopAvatar() {
    const btn = ensureTopAvatar();
    if (!btn) return;
    btn.textContent = '';
    if (!state.me) {
      btn.hidden = true;
      return;
    }
    btn.hidden = false;
    btn.setAttribute('aria-label', t('avatarJumpHint'));
    btn.title = t('avatarJumpHint');
    btn.append(buildAvatar('xs'));
  }

  async function uploadAvatarFile(file, changeBtn, resetBtn, fileInput, errorBox) {
    clearError(errorBox);
    setBusy(changeBtn, true, t('avatarChange'), t('avatarUploading'));
    if (resetBtn) resetBtn.disabled = true;
    if (fileInput) fileInput.disabled = true;
    try {
      const payload = await compressAvatarFile(file);
      const data = await api('/me/avatar', {
        method: 'POST',
        body: { imageBase64: payload.imageBase64, mime: payload.mime },
      });
      state.me = Object.assign({}, state.me, {
        avatarVersion: Number(data && data.avatarVersion ? data.avatarVersion : 0),
        hasAvatar: true,
      });
      state.dashboardNotice = t('avatarUpdated');
      render();
    } catch (err) {
      if (handleAuthFailure(err)) return;
      showError(errorBox, err);
    } finally {
      if (changeBtn.isConnected) {
        setBusy(changeBtn, false, t('avatarChange'), t('avatarUploading'));
        if (resetBtn) resetBtn.disabled = false;
        if (fileInput) fileInput.disabled = false;
      }
    }
  }

  async function resetAvatar(resetBtn, changeBtn, fileInput, errorBox) {
    if (!window.confirm(t('avatarResetConfirm'))) return;
    clearError(errorBox);
    setBusy(resetBtn, true, t('avatarReset'), t('avatarUploading'));
    if (changeBtn) changeBtn.disabled = true;
    if (fileInput) fileInput.disabled = true;
    try {
      const data = await api('/me/avatar', { method: 'DELETE' });
      state.me = Object.assign({}, state.me, {
        avatarVersion: Number(data && data.avatarVersion ? data.avatarVersion : 0),
        hasAvatar: false,
      });
      state.dashboardNotice = t('avatarResetDone');
      render();
    } catch (err) {
      if (handleAuthFailure(err)) return;
      showError(errorBox, err);
    } finally {
      if (resetBtn.isConnected) {
        setBusy(resetBtn, false, t('avatarReset'), t('avatarUploading'));
        if (changeBtn) changeBtn.disabled = false;
        if (fileInput) fileInput.disabled = false;
      }
    }
  }

  function goLogin(noticeText, kind) {
    state.me = null;
    state.devices = [];
    state.loginCaptchaRequired = false;
    state.captchaToken = null;
    state.challengeToken = null;
    state.totpSetup = null;
    state.recoveryCodes = null;
    state.archiveStatus = null;
    state.archiveItems = null;
    state.archiveLoadError = null;
    state.requests = [];
    state.requestsError = null;
    state.loginNotice = noticeText || null;
    state.loginNoticeKind = kind || 'ok';
    state.view = 'login';
    render();
  }

  function renderStatic() {
    brandName.textContent = t('brand');
    langToggle.textContent = state.lang === 'zh' ? 'English' : '中文';
    homeLink.textContent = t('home');
    footerText.textContent = t('footer');
    document.documentElement.lang = state.lang === 'zh' ? 'zh-CN' : 'en';
    document.title = t('brand') + ' · ' + (state.lang === 'zh' ? '账号中心' : 'Account');
    renderTopAvatar();
  }

  // ================= 人机验证组件 =================
  const scriptCache = new Map();

  function loadScript(src) {
    if (scriptCache.has(src)) return scriptCache.get(src);
    const p = new Promise((resolve, reject) => {
      const s = document.createElement('script');
      s.src = src;
      s.async = true;
      s.onload = () => resolve();
      s.onerror = () => reject(new Error('script load failed'));
      document.head.appendChild(s);
    });
    scriptCache.set(src, p);
    p.catch(() => scriptCache.delete(src));
    return p;
  }

  async function mountCaptcha(container) {
    if (!container || !state.config) return;
    const cap = state.config.captcha || { provider: 'off' };
    container.dataset.mounted = '1';
    container.textContent = '';
    state.captchaToken = null;
    state.captchaReset = null;
    if (!cap.configured) {
      container.append(notice(t('captchaMisconfigured'), 'warn'));
      return;
    }
    if (cap.provider === 'off') return;
    try {
      if (cap.provider === 'cap') {
        window.CAP_CUSTOM_WASM_URL = '/cap-wasm/cap_wasm_bg.wasm';
        window.CAP_CUSTOM_HASHWX_URL = '/cap-wasm/hashwx.wasm';
        window.CAP_PAKO_URL = '/cap-pako.js';
        await loadScript('/cap-widget.js');
        if (!container.isConnected) return;
        const widget = document.createElement('cap-widget');
        widget.setAttribute('data-cap-api-endpoint', cap.apiEndpoint || '/api/account/captcha/');
        widget.setAttribute('data-cap-theme', 'dark');
        widget.setAttribute('data-cap-i18n-initial-state', t('capInitial'));
        widget.setAttribute('data-cap-i18n-verifying-label', t('capVerifying'));
        widget.setAttribute('data-cap-i18n-solved-label', t('capSolved'));
        widget.setAttribute('data-cap-i18n-error-label', t('capError'));
        widget.addEventListener('solve', (event) => {
          state.captchaToken = (event && event.detail && event.detail.token) || widget.token || '';
        });
        widget.addEventListener('reset', () => {
          state.captchaToken = null;
        });
        widget.addEventListener('error', () => {
          state.captchaToken = null;
        });
        container.append(widget);
        state.captchaReset = () => {
          state.captchaToken = null;
          try {
            if (typeof widget.reset === 'function') widget.reset();
          } catch (_) {
            /* 忽略组件重置异常 */
          }
        };
      } else if (cap.provider === 'turnstile') {
        await loadScript(cap.scriptUrl);
        if (!container.isConnected || !window.turnstile) return;
        const host = h('div');
        container.append(host);
        const widgetId = window.turnstile.render(host, {
          sitekey: cap.siteKey,
          theme: 'dark',
          callback: (token) => {
            state.captchaToken = token || '';
          },
          'expired-callback': () => {
            state.captchaToken = null;
          },
          'error-callback': () => {
            state.captchaToken = null;
          },
        });
        state.captchaReset = () => {
          state.captchaToken = null;
          try {
            window.turnstile.reset(widgetId);
          } catch (_) {
            /* 忽略组件重置异常 */
          }
        };
      } else if (cap.provider === 'hcaptcha') {
        await loadScript(cap.scriptUrl);
        if (!container.isConnected || !window.hcaptcha) return;
        const host = h('div');
        container.append(host);
        const widgetId = window.hcaptcha.render(host, {
          sitekey: cap.siteKey,
          theme: 'dark',
          callback: (token) => {
            state.captchaToken = token || '';
          },
          'expired-callback': () => {
            state.captchaToken = null;
          },
          'error-callback': () => {
            state.captchaToken = null;
          },
        });
        state.captchaReset = () => {
          state.captchaToken = null;
          try {
            window.hcaptcha.reset(widgetId);
          } catch (_) {
            /* 忽略组件重置异常 */
          }
        };
      }
    } catch (_) {
      if (container.isConnected) container.append(notice(t('captchaLoadFailed'), 'error'));
    }
  }

  function resetCaptcha() {
    state.captchaToken = null;
    if (typeof state.captchaReset === 'function') {
      try {
        state.captchaReset();
      } catch (_) {
        /* 忽略重置异常 */
      }
    }
  }

  function captchaRequiredNow(isLogin) {
    const cap = (state.config && state.config.captcha) || { provider: 'off' };
    const provider = cap.provider || 'off';
    if (provider === 'off' && cap.configured !== false) return false;
    if (isLogin) return state.loginCaptchaRequired;
    return true;
  }

  function buildCaptchaBlock(show) {
    const slot = h('div', { class: 'captcha-host' });
    const wrap = h('div', { class: 'captcha-wrap', hidden: !show }, slot, h('p', { class: 'captcha-hint', text: show ? t('captchaHint') : '' }));
    return { wrap, slot };
  }

  function mountCaptchaSoon(container, show) {
    if (!show) return;
    setTimeout(() => {
      if (container.isConnected) mountCaptcha(container);
    }, 0);
  }

  // ================= 视图：登录 =================
  function renderLogin() {
    const card = h('section', { class: 'card narrow' });
    card.append(
      h('h1', { class: 'page-title', text: t('loginTitle') }),
      h('p', { class: 'page-sub', text: t('loginSub') }),
    );
    if (state.loginNotice) {
      card.append(notice(state.loginNotice, state.loginNoticeKind || 'ok'));
      state.loginNotice = null;
    }
    if (state.config && state.config.mailConfigured === false) {
      card.append(notice(t('mailNotConfigured'), 'warn'));
    }

    const identifier = textInput('identifier', 'text', 'username', t('identifierPlaceholder'));
    const password = textInput('password', 'password', 'current-password', '');
    const showCaptcha = captchaRequiredNow(true);
    const capBlock = buildCaptchaBlock(showCaptcha);
    const errorBox = h('div', { class: 'form-error notice error', hidden: true });
    const submit = h('button', { class: 'btn primary', type: 'submit', text: t('login') });

    const form = h(
      'form',
      { novalidate: true },
      field(t('identifier'), identifier),
      field(t('password'), password),
      capBlock.wrap,
      errorBox,
      h('div', { class: 'actions end' }, submit),
    );

    form.addEventListener('submit', async (event) => {
      event.preventDefault();
      clearError(errorBox);
      if (state.config.captcha.configured && captchaRequiredNow(true) && !state.captchaToken) {
        errorBox.textContent = t('captchaRequired');
        errorBox.hidden = false;
        return;
      }
      setBusy(submit, true, t('login'), t('loggingIn'));
      try {
        const data = await api('/login', {
          method: 'POST',
          body: {
            identifier: identifier.value,
            password: password.value,
            captchaToken: state.captchaToken || undefined,
          },
        });
        state.loginCaptchaRequired = false;
        state.captchaToken = null;
        if (data.twoFactorRequired) {
          state.challengeToken = data.challengeToken;
          state.view = 'twofa';
          render();
          return;
        }
        state.me = data.account;
        await loadDevices();
        state.view = 'dashboard';
        render();
      } catch (err) {
        const data = err.data || {};
        if (err.code === 'email_not_verified') {
          state.pendingEmail = data.email || identifier.value;
          state.view = 'verifyPending';
          render();
          return;
        }
        const needCaptcha =
          data.captchaRequired === true ||
          err.code === 'captcha_required' ||
          err.code === 'captcha_invalid';
        if (needCaptcha) {
          state.loginCaptchaRequired = true;
          capBlock.wrap.hidden = false;
          const hint = capBlock.wrap.querySelector('.captcha-hint');
          if (hint) hint.textContent = t('captchaLoginHint');
          if (!capBlock.slot.dataset.mounted) {
            mountCaptcha(capBlock.slot);
          } else if (data.resetCaptcha || err.code === 'captcha_invalid') {
            resetCaptcha();
          }
        } else if (data.resetCaptcha) {
          resetCaptcha();
        }
        showError(errorBox, err);
      } finally {
        if (submit.isConnected) setBusy(submit, false, t('login'), t('loggingIn'));
      }
    });

    card.append(form);
    const links = h('div', { class: 'actions between' });
    const left = h('span', { class: 'muted' });
    if (state.config && state.config.registrationMode !== 'closed') {
      left.append(
        t('noAccount') + ' ',
        h('button', {
          class: 'btn link',
          type: 'button',
          text: t('registerLink'),
          on: { click: () => { state.view = 'register'; state.captchaToken = null; render(); } },
        }),
      );
    } else {
      left.textContent = t('registerClosed');
    }
    links.append(
      left,
      h('button', {
        class: 'btn link',
        type: 'button',
        text: t('forgotLink'),
        on: { click: () => { state.view = 'forgot'; state.forgotSent = false; state.captchaToken = null; render(); } },
      }),
    );
    card.append(links);
    app.append(card);
    mountCaptchaSoon(capBlock.slot, showCaptcha);
  }

  // ================= 视图：注册 =================
  function renderRegister() {
    const card = h('section', { class: 'card narrow' });
    card.append(
      h('h1', { class: 'page-title', text: t('registerTitle') }),
      h('p', { class: 'page-sub', text: t('registerSub') }),
    );
    if (state.config.registrationMode === 'closed') {
      card.append(notice(t('registerClosed'), 'warn'));
      card.append(
        h('div', { class: 'actions' }, h('button', {
          class: 'btn',
          type: 'button',
          text: t('backToLogin'),
          on: { click: () => goLogin(null) },
        })),
      );
      app.append(card);
      return;
    }
    const mailReady = state.config.mailConfigured !== false;
    if (!mailReady) card.append(notice(t('mailNotConfigured'), 'warn'));

    const username = textInput('username', 'text', 'username', '');
    const email = textInput('email', 'email', 'email', '');
    const password = textInput('password', 'password', 'new-password', '');
    const confirm = textInput('confirm', 'password', 'new-password', '');
    const invite = textInput('inviteCode', 'text', 'off', '');
    const showCaptcha = captchaRequiredNow(false);
    const capBlock = buildCaptchaBlock(showCaptcha);
    const errorBox = h('div', { class: 'form-error notice error', hidden: true });
    const submit = h('button', { class: 'btn primary', type: 'submit', text: t('submitRegister'), disabled: !mailReady });

    const form = h(
      'form',
      { novalidate: true },
      field(t('username'), username, t('usernameHint')),
      field(t('email'), email),
      field(t('password'), password, t('passwordHint')),
      field(t('confirmPassword'), confirm),
    );
    if (state.config.inviteRequired) {
      form.append(field(t('invite'), invite, t('inviteHint')));
    }
    form.append(capBlock.wrap, errorBox, h('div', { class: 'actions end' }, submit));

    form.addEventListener('submit', async (event) => {
      event.preventDefault();
      clearError(errorBox);
      if (!mailReady) return;
      if (password.value !== confirm.value) {
        errorBox.textContent = t('passwordMismatch');
        errorBox.hidden = false;
        return;
      }
      if (state.config.captcha.configured && captchaRequiredNow(false) && !state.captchaToken) {
        errorBox.textContent = t('captchaRequired');
        errorBox.hidden = false;
        return;
      }
      setBusy(submit, true, t('submitRegister'), t('submitting'));
      try {
        await api('/register', {
          method: 'POST',
          body: {
            username: username.value,
            email: email.value,
            password: password.value,
            inviteCode: state.config.inviteRequired ? invite.value : undefined,
            captchaToken: state.captchaToken || undefined,
          },
        });
        state.pendingEmail = email.value.trim();
        state.loginNotice = null;
        state.view = 'verifyPending';
        render();
      } catch (err) {
        if ((err.data || {}).resetCaptcha || err.code === 'captcha_invalid') resetCaptcha();
        showError(errorBox, err);
      } finally {
        if (submit.isConnected) setBusy(submit, false, t('submitRegister'), t('submitting'));
      }
    });

    card.append(form);
    if (!mailReady) {
      submit.disabled = true;
    }
    card.append(
      h('div', { class: 'actions' }, h('span', { class: 'muted', text: t('haveAccount') + ' ' }),
        h('button', { class: 'btn link', type: 'button', text: t('loginLink'), on: { click: () => goLogin(null) } })),
    );
    app.append(card);
    mountCaptchaSoon(capBlock.slot, showCaptcha);
  }

  // ================= 视图：待验证 / 验证中 =================
  function renderVerifyPending() {
    const card = h('section', { class: 'card narrow center' });
    card.append(
      h('h1', { class: 'page-title', text: t('verifyPendingTitle') }),
      h('p', { class: 'page-sub', text: t('verifyPendingBody', { email: state.pendingEmail || '' }) }),
    );
    const msg = h('div', { class: 'form-error notice ok', hidden: true });
    const resend = h('button', { class: 'btn primary', type: 'button', text: t('resend') });
    resend.addEventListener('click', async () => {
      clearError(msg);
      setBusy(resend, true, t('resend'), t('resending'));
      try {
        const data = await api('/resend-verification', {
          method: 'POST',
          body: { email: state.pendingEmail || '' },
        });
        msg.textContent = t('resendDone');
        msg.className = 'form-error notice ok';
        msg.hidden = false;
      } catch (err) {
        showError(msg, err);
        msg.className = 'form-error notice error';
      } finally {
        setBusy(resend, false, t('resend'), t('resending'));
      }
    });
    card.append(
      h('div', { class: 'actions', style: null }, resend),
      msg,
      h('div', { class: 'actions' }, h('button', {
        class: 'btn link',
        type: 'button',
        text: t('backToLogin'),
        on: { click: () => goLogin(null) },
      })),
    );
    app.append(card);
  }

  function renderVerifying() {
    const card = h('section', { class: 'card narrow center' });
    card.append(
      h('h1', { class: 'page-title', text: t('verifyingTitle') }),
      h('p', { class: 'page-sub', text: t('verifyingBody') }),
    );
    app.append(card);
  }

  async function handleVerifyToken(token) {
    state.verifyToken = token;
    state.view = 'verifying';
    render();
    try {
      const data = await api('/verify-email', { method: 'POST', body: { token } });
      state.me = data.account;
      await loadDevices();
      state.dashboardNotice = t('verifySuccess');
      state.view = 'dashboard';
      render();
    } catch (err) {
      state.view = 'login';
      state.loginNotice = errorText(err) || t('verifyFailed');
      state.loginNoticeKind = 'error';
      render();
    }
  }

  // ================= 视图：二次验证 =================
  function renderTwoFactor() {
    const card = h('section', { class: 'card narrow' });
    card.append(
      h('h1', { class: 'page-title', text: t('twofaTitle') }),
      h('p', { class: 'page-sub', text: t('twofaSub') }),
    );
    const code = textInput('code', 'text', 'one-time-code', '');
    const errorBox = h('div', { class: 'form-error notice error', hidden: true });
    const submit = h('button', { class: 'btn primary', type: 'submit', text: t('verify') });
    const form = h(
      'form',
      { novalidate: true },
      field(t('twofaCode'), code),
      errorBox,
      h('div', { class: 'actions between' },
        h('button', { class: 'btn link', type: 'button', text: t('backToLogin'), on: { click: () => goLogin(null) } }),
        submit),
    );
    form.addEventListener('submit', async (event) => {
      event.preventDefault();
      clearError(errorBox);
      if (!state.challengeToken) {
        goLogin(t('twofaExpired'), 'error');
        return;
      }
      setBusy(submit, true, t('verify'), t('verifying'));
      try {
        const data = await api('/login/2fa', {
          method: 'POST',
          body: { challengeToken: state.challengeToken, code: code.value },
        });
        state.challengeToken = null;
        state.me = data.account;
        await loadDevices();
        state.view = 'dashboard';
        render();
      } catch (err) {
        if (err.code === 'challenge_expired') {
          goLogin(t('twofaExpired'), 'error');
          return;
        }
        showError(errorBox, err);
      } finally {
        if (submit.isConnected) setBusy(submit, false, t('verify'), t('verifying'));
      }
    });
    card.append(form);
    app.append(card);
  }

  // ================= 视图：忘记密码 / 重置密码 / 邮箱确认 =================
  function renderForgot() {
    const card = h('section', { class: 'card narrow' });
    card.append(
      h('h1', { class: 'page-title', text: t('forgotTitle') }),
      h('p', { class: 'page-sub', text: t('forgotSub') }),
    );
    if (state.forgotSent) {
      card.append(notice(t('forgotSent'), 'ok'));
      card.append(
        h('div', { class: 'actions' },
          h('button', { class: 'btn', type: 'button', text: t('backToLogin'), on: { click: () => goLogin(null) } }),
        ),
      );
      app.append(card);
      return;
    }
    const mailReady = state.config.mailConfigured !== false;
    if (!mailReady) card.append(notice(t('mailNotConfigured'), 'warn'));
    const email = textInput('email', 'email', 'email', '');
    const showCaptcha = captchaRequiredNow(false);
    const capBlock = buildCaptchaBlock(showCaptcha);
    const errorBox = h('div', { class: 'form-error notice error', hidden: true });
    const submit = h('button', { class: 'btn primary', type: 'submit', text: t('sendReset'), disabled: !mailReady });
    const form = h('form', { novalidate: true }, field(t('email'), email), capBlock.wrap, errorBox,
      h('div', { class: 'actions between' },
        h('button', { class: 'btn link', type: 'button', text: t('backToLogin'), on: { click: () => goLogin(null) } }),
        submit));
    form.addEventListener('submit', async (event) => {
      event.preventDefault();
      clearError(errorBox);
      if (!mailReady) return;
      if (state.config.captcha.configured && captchaRequiredNow(false) && !state.captchaToken) {
        errorBox.textContent = t('captchaRequired');
        errorBox.hidden = false;
        return;
      }
      setBusy(submit, true, t('sendReset'), t('submitting'));
      try {
        await api('/password/forgot', {
          method: 'POST',
          body: { email: email.value, captchaToken: state.captchaToken || undefined },
        });
        state.forgotSent = true;
        render();
      } catch (err) {
        if ((err.data || {}).resetCaptcha || err.code === 'captcha_invalid') resetCaptcha();
        showError(errorBox, err);
      } finally {
        if (submit.isConnected) setBusy(submit, false, t('sendReset'), t('submitting'));
      }
    });
    card.append(form);
    app.append(card);
    mountCaptchaSoon(capBlock.slot, showCaptcha);
  }

  function renderReset() {
    const card = h('section', { class: 'card narrow' });
    card.append(
      h('h1', { class: 'page-title', text: t('resetTitle') }),
      h('p', { class: 'page-sub', text: t('resetSub') }),
    );
    const password = textInput('password', 'password', 'new-password', '');
    const confirm = textInput('confirm', 'password', 'new-password', '');
    const errorBox = h('div', { class: 'form-error notice error', hidden: true });
    const submit = h('button', { class: 'btn primary', type: 'submit', text: t('resetSubmit') });
    const form = h('form', { novalidate: true },
      field(t('newPassword'), password, t('passwordHint')),
      field(t('confirmPassword'), confirm),
      errorBox,
      h('div', { class: 'actions between' },
        h('button', { class: 'btn link', type: 'button', text: t('backToLogin'), on: { click: () => goLogin(null) } }),
        submit));
    form.addEventListener('submit', async (event) => {
      event.preventDefault();
      clearError(errorBox);
      if (password.value !== confirm.value) {
        errorBox.textContent = t('passwordMismatch');
        errorBox.hidden = false;
        return;
      }
      setBusy(submit, true, t('resetSubmit'), t('submitting'));
      try {
        await api('/password/reset', {
          method: 'POST',
          body: { token: state.resetToken, password: password.value },
        });
        state.resetToken = null;
        goLogin(t('resetDone'));
      } catch (err) {
        showError(errorBox, err);
      } finally {
        if (submit.isConnected) setBusy(submit, false, t('resetSubmit'), t('submitting'));
      }
    });
    card.append(form);
    app.append(card);
  }

  function renderChangeEmailConfirm() {
    const card = h('section', { class: 'card narrow' });
    card.append(
      h('h1', { class: 'page-title', text: t('changeEmailConfirmTitle') }),
      h('p', { class: 'page-sub', text: t('changeEmailConfirmSub') }),
    );
    const errorBox = h('div', { class: 'form-error notice error', hidden: true });
    const confirmBtn = h('button', { class: 'btn primary', type: 'button', text: t('confirmChange') });
    confirmBtn.addEventListener('click', async () => {
      clearError(errorBox);
      setBusy(confirmBtn, true, t('confirmChange'), t('confirming'));
      try {
        await api('/email/change/confirm', { method: 'POST', body: { token: state.changeEmailToken } });
        state.changeEmailToken = null;
        goLogin(t('changeEmailDone'));
      } catch (err) {
        showError(errorBox, err);
      } finally {
        if (confirmBtn.isConnected) setBusy(confirmBtn, false, t('confirmChange'), t('confirming'));
      }
    });
    card.append(
      h('div', { class: 'actions' }, confirmBtn),
      errorBox,
      h('div', { class: 'actions' }, h('button', {
        class: 'btn link',
        type: 'button',
        text: t('backToLogin'),
        on: { click: () => goLogin(null) },
      })),
    );
    app.append(card);
  }

  // ================= 视图：个人中心 =================
  async function loadDevices() {
    const data = await api('/devices');
    state.devices = Array.isArray(data.devices) ? data.devices : [];
  }

  async function refreshMe() {
    const data = await api('/me');
    state.me = data.account;
  }

  async function loadArchiveItems() {
    if (!state.archiveStatus || !state.archiveStatus.unlocked) {
      state.archiveItems = null;
      return;
    }
    try {
      const data = await api('/archive?limit=50');
      state.archiveItems = Array.isArray(data.items) ? data.items : [];
      if (state.archiveStatus) state.archiveStatus.expiresAt = data.accessExpiresAt || state.archiveStatus.expiresAt;
    } catch (err) {
      if (handleAuthFailure(err)) return;
      state.archiveItems = [];
      if (err && err.code === 'archive_locked') {
        state.archiveStatus.unlocked = false;
        state.archiveStatus.expiresAt = null;
      }
    }
  }

  async function loadArchiveStatus() {
    try {
      const data = await api('/archive/status');
      state.archiveStatus = data;
      // 用服务端时间校准剩余有效期倒计时，避免本机时钟偏差导致剩余时间/到期判断跳变。
      if (typeof data.serverTime === 'number') {
        state.archiveClockOffsetMs = data.serverTime - Date.now();
      }
      state.archiveLoadError = null;
      if (data.unlocked) await loadArchiveItems();
      else state.archiveItems = null;
    } catch (err) {
      if (handleAuthFailure(err)) return;
      state.archiveLoadError = err;
      state.archiveStatus = null;
    }
  }

  // ===== 网页只读收信：解锁有效期（5 分钟–24 小时可调，默认 15 分钟）与剩余有效期 =====
  const ARCHIVE_TTL_MIN_MINUTES = 5;
  const ARCHIVE_TTL_MAX_MINUTES = 24 * 60;
  const ARCHIVE_TTL_DEFAULT_MINUTES = 15;
  const ARCHIVE_TTL_STORAGE_KEY = 'fn_archive_unlock_ttl';

  /// 把「数值 + 单位」解析为分钟数；非法或越界（5–1440 分钟）返回 null。
  function archiveTtlToMinutes(rawValue, unit) {
    const text = String(rawValue == null ? '' : rawValue).trim();
    if (!/^\d+$/.test(text)) return null;
    const n = Number(text);
    const minutes = unit === 'hour' ? n * 60 : n;
    if (minutes < ARCHIVE_TTL_MIN_MINUTES || minutes > ARCHIVE_TTL_MAX_MINUTES) return null;
    return minutes;
  }

  /// 剩余解锁有效期格式：不足 1 小时显示 MM:SS，1 小时及以上显示 H:MM:SS。
  function formatArchiveRemaining(ms) {
    const totalSec = Math.max(0, Math.ceil((Number(ms) || 0) / 1000));
    const h = Math.floor(totalSec / 3600);
    const m = Math.floor((totalSec % 3600) / 60);
    const s = totalSec % 60;
    const pad = (n) => String(n).padStart(2, '0');
    return h > 0 ? h + ':' + pad(m) + ':' + pad(s) : pad(m) + ':' + pad(s);
  }

  function readSavedArchiveTtl() {
    try {
      const saved = JSON.parse(localStorage.getItem(ARCHIVE_TTL_STORAGE_KEY) || 'null');
      if (saved && archiveTtlToMinutes(saved.value, saved.unit) !== null) {
        return { value: String(saved.value), unit: saved.unit === 'hour' ? 'hour' : 'min' };
      }
    } catch (_) {
      /* 忽略本地偏好损坏 */
    }
    return { value: String(ARCHIVE_TTL_DEFAULT_MINUTES), unit: 'min' };
  }

  function rememberArchiveTtl(rawValue, unit) {
    try {
      localStorage.setItem(
        ARCHIVE_TTL_STORAGE_KEY,
        JSON.stringify({ value: String(rawValue).trim(), unit: unit === 'hour' ? 'hour' : 'min' }),
      );
    } catch (_) {
      /* 忽略本地存储不可用 */
    }
  }

  function archiveNowMs() {
    return Date.now() + (Number(state.archiveClockOffsetMs) || 0);
  }

  function stopArchiveTicker() {
    if (archiveTicker) {
      clearInterval(archiveTicker);
      archiveTicker = null;
    }
  }

  /// 启动剩余有效期倒计时：每秒原地更新文本；到 0 后重拉状态并整页渲染回锁定态。
  function startArchiveTicker(remainingEl) {
    stopArchiveTicker();
    const expiresAt = Number(state.archiveStatus && state.archiveStatus.expiresAt) || 0;
    if (!expiresAt) {
      remainingEl.textContent = '—';
      return;
    }
    const paint = () => {
      const left = expiresAt - archiveNowMs();
      remainingEl.textContent = formatArchiveRemaining(left);
      return left;
    };
    paint();
    archiveTicker = setInterval(() => {
      if (!remainingEl.isConnected) {
        stopArchiveTicker();
        return;
      }
      if (paint() > 0) return;
      stopArchiveTicker();
      if (state.view !== 'dashboard') return;
      loadArchiveStatus().then(() => {
        if (state.view !== 'dashboard') return;
        if (state.archiveLoadError || !state.archiveStatus) {
          render();
          return;
        }
        if (state.archiveStatus.unlocked) {
          // 别的标签页延长了有效期：按新到期时间重画并继续倒计时。
          render();
          return;
        }
        state.dashboardNotice = t('archiveUnlockExpired');
        render();
      });
    }, 1000);
  }

  async function loadRequests() {
    try {
      const data = await api('/requests?limit=20');
      state.requests = Array.isArray(data.requests) ? data.requests : [];
      state.requestsError = null;
    } catch (err) {
      if (handleAuthFailure(err)) return;
      state.requests = [];
      state.requestsError = err;
    }
  }

  function scheduleRequestsRefresh() {
    if (requestsTimer) {
      clearTimeout(requestsTimer);
      requestsTimer = null;
    }
    const open = state.requests.some((r) => r && (r.status === 'pending' || r.status === 'dispatched'));
    if (!open) return;
    requestsTimer = setTimeout(async () => {
      requestsTimer = null;
      if (state.view !== 'dashboard') return;
      await loadRequests();
      if (state.view !== 'dashboard') return;
      // 后台轮询只刷新快捷请求列表节点：原实现每 3s 全量 render()，会把正在输入的
      // 改密密码、TOTP、换邮箱、归档验证码和快捷草稿清空。其余定时链路由这里接续。
      if (updateQuickRequestsListInPlace()) {
        scheduleRequestsRefresh();
      } else {
        render();
      }
    }, 3000);
  }

  function handleAuthFailure(err) {
    if (err && err.status === 401) {
      goLogin(t('sessionExpired'), 'error');
      return true;
    }
    return false;
  }

  // 设备状态快照展示：标签、枚举、单位、时间全部本地化，不把原始 JSON 键/枚举码直接甩给用户。
  // 字段与单位口径对齐原生 DeviceSnapshot.kt 与 Dart device_snapshot_page.dart。
  function snapshotDisplayRows(data) {
    if (!data || typeof data !== 'object' || Array.isArray(data)) return [];
    const handled = new Set();
    const rows = [];
    const has = (k) => Object.prototype.hasOwnProperty.call(data, k) && data[k] !== null && data[k] !== undefined && data[k] !== '';
    const numOf = (k) => {
      if (!has(k)) return null;
      const n = Number(data[k]);
      return Number.isFinite(n) ? n : null;
    };
    const boolText = (v) => (v ? t('snapYes') : t('snapNo'));
    const add = (label, value, keys) => {
      if (value === null || value === undefined || value === '') return;
      for (const k of keys || []) handled.add(k);
      rows.push({ label, value: String(value) });
    };
    const chargingStateText = (st) => {
      if (st === 'charging') return t('snapStateCharging');
      if (st === 'full') return t('snapStateFull');
      if (st === 'not_charging') return t('snapStateNotCharging');
      if (st === 'discharging') return t('snapStateDischarging');
      return null;
    };
    const networkText = (n) => {
      if (n === 'wifi') return t('snapNetWifi');
      if (n === 'cellular') return t('snapNetCellular');
      if (n === 'vpn') return t('snapNetVpn');
      if (n === 'ethernet') return t('snapNetEthernet');
      if (n === 'none') return t('snapNetNone');
      if (n === 'other') return t('snapNetOther');
      return String(n);
    };
    const bandwidthText = (kbps) => (kbps >= 1000 ? (kbps / 1000).toFixed(1) + ' Mbps' : Math.round(kbps) + ' Kbps');
    const gb = (mb) => (mb / 1024).toFixed(1);

    if (has('brand')) add(t('snapBrand'), data.brand, ['brand']);
    if (has('model')) add(t('snapModel'), data.model, ['model']);
    if (has('manufacturer')) add(t('snapManufacturer'), data.manufacturer, ['manufacturer']);

    const osVersion = has('osVersion') ? String(data.osVersion) : null;
    const sdkInt = numOf('sdkInt');
    if (osVersion && sdkInt !== null) {
      add(t('snapOsVersion'), t('snapOsWithSdk', { version: osVersion, sdk: sdkInt }), ['osVersion', 'sdkInt']);
    } else if (osVersion) {
      add(t('snapOsVersion'), t('snapOsOnly', { version: osVersion }), ['osVersion']);
    } else if (sdkInt !== null) {
      add(t('snapOsVersion'), t('snapSdkOnly', { sdk: sdkInt }), ['sdkInt']);
    }

    if (has('network')) add(t('snapNetwork'), networkText(data.network), ['network']);
    if (has('networkValidated')) add(t('snapNetworkValidated'), boolText(Boolean(data.networkValidated)), ['networkValidated']);
    if (has('networkMetered')) add(t('snapNetworkMetered'), boolText(Boolean(data.networkMetered)), ['networkMetered']);
    const down = numOf('networkDownKbps');
    if (down !== null) add(t('snapNetworkDown'), bandwidthText(down), ['networkDownKbps']);
    const up = numOf('networkUpKbps');
    if (up !== null) add(t('snapNetworkUp'), bandwidthText(up), ['networkUpKbps']);
    const cellDbm = numOf('cellularSignalDbm');
    if (cellDbm !== null) add(t('snapCellularDbm'), cellDbm + ' dBm', ['cellularSignalDbm']);
    const cellLevel = numOf('cellularSignalLevel');
    if (cellLevel !== null) add(t('snapCellularLevel'), cellLevel + ' / 4', ['cellularSignalLevel']);
    const wifiRssi = numOf('wifiRssiDbm');
    if (wifiRssi !== null) add(t('snapWifiRssi'), wifiRssi + ' dBm', ['wifiRssiDbm']);

    const batteryLevel = numOf('batteryLevel');
    if (batteryLevel !== null) add(t('snapBattery'), Math.round(batteryLevel) + '%', ['batteryLevel']);
    // batteryChargingState（三档）与 batteryCharging（布尔）同时存在时只展示三档那一行，避免同一件事重复两行。
    const chargingState = has('batteryChargingState') ? chargingStateText(data.batteryChargingState) : null;
    if (chargingState) {
      add(t('snapChargingState'), chargingState, ['batteryChargingState', 'batteryCharging']);
    } else if (has('batteryChargingState')) {
      add(t('snapChargingState'), String(data.batteryChargingState), ['batteryChargingState']);
      handled.add('batteryChargingState');
    }
    if (!handled.has('batteryCharging') && has('batteryCharging')) {
      add(t('snapCharging'), boolText(Boolean(data.batteryCharging)), ['batteryCharging']);
    }
    const tempC = numOf('batteryTemperatureC');
    if (tempC !== null) {
      add(t('snapBatteryTemp'), tempC.toFixed(1) + (state.lang === 'zh' ? '℃' : '°C'), ['batteryTemperatureC']);
    }

    const storageTotal = numOf('storageTotalMb');
    const storageFree = numOf('storageFreeMb');
    if (storageTotal !== null && storageFree !== null) {
      add(
        t('snapStorage'),
        t('snapStorageCombined', { used: gb(Math.max(0, storageTotal - storageFree)), total: gb(storageTotal) }),
        ['storageTotalMb', 'storageFreeMb'],
      );
    } else {
      if (storageTotal !== null) add(t('snapStorageTotal'), gb(storageTotal) + ' GB', ['storageTotalMb']);
      if (storageFree !== null) add(t('snapStorageFree'), gb(storageFree) + ' GB', ['storageFreeMb']);
    }

    const memTotal = numOf('memoryTotalMb');
    const memAvail = numOf('memoryAvailableMb');
    if (memTotal !== null && memAvail !== null) {
      add(
        t('snapMemory'),
        t('snapMemoryCombined', { avail: gb(memAvail), total: gb(memTotal) }),
        ['memoryTotalMb', 'memoryAvailableMb'],
      );
    } else {
      if (memTotal !== null) add(t('snapMemoryTotal'), gb(memTotal) + ' GB', ['memoryTotalMb']);
      if (memAvail !== null) add(t('snapMemoryAvailable'), gb(memAvail) + ' GB', ['memoryAvailableMb']);
    }

    const brightness = numOf('brightnessPercent');
    if (brightness !== null) {
      handled.add('brightnessPercent');
      const mode = data.brightnessMode === 'auto' ? t('snapModeAuto') : data.brightnessMode === 'manual' ? t('snapModeManual') : null;
      if (mode) handled.add('brightnessMode');
      add(
        t('snapBrightness'),
        mode ? t('snapBrightnessCombined', { pct: Math.round(brightness), mode }) : Math.round(brightness) + '%',
        ['brightnessPercent'],
      );
    } else if (has('brightnessMode')) {
      const mode = data.brightnessMode === 'auto' ? t('snapModeAuto') : data.brightnessMode === 'manual' ? t('snapModeManual') : null;
      if (mode) add(t('snapBrightness'), mode, ['brightnessMode']);
    }

    const uptimeSec = numOf('uptimeSeconds');
    if (uptimeSec !== null && uptimeSec >= 0) {
      const totalSec = Math.floor(uptimeSec);
      const d = Math.floor(totalSec / 86400);
      const h = Math.floor((totalSec % 86400) / 3600);
      const m = Math.floor((totalSec % 3600) / 60);
      const text = d > 0 ? t('snapUptimeDhms', { d, h, m }) : h > 0 ? t('snapUptimeHm', { h, m }) : t('snapUptimeM', { m });
      add(t('snapUptime'), text, ['uptimeSeconds']);
    }

    if (has('online')) {
      const val = typeof data.online === 'boolean' ? (data.online ? t('online') : t('offline')) : String(data.online);
      add(t('snapOnlineState'), val, ['online']);
    }
    const capturedMs = numOf('capturedAtMs');
    if (capturedMs !== null && capturedMs > 0) add(t('snapCapturedAt'), fmtDate(capturedMs), ['capturedAtMs']);

    // 未来新增的未知字段兜底排在末尾，不静默丢字段；布尔/空值/对象也转成可读形式。
    for (const key of Object.keys(data).sort()) {
      if (handled.has(key)) continue;
      const v = data[key];
      let shown;
      if (v === null || v === undefined) shown = '—';
      else if (typeof v === 'boolean') shown = boolText(v);
      else if (Array.isArray(v)) shown = v.join('、') || '—';
      else if (typeof v === 'object') shown = JSON.stringify(v);
      else shown = String(v);
      rows.push({ label: key, value: shown });
    }
    return rows;
  }

  function buildDeviceItem(device, dashboardNoticeRef) {
    const item = h('article', { class: 'device-item' });
    const trustBadgeSlot = h('span', { class: 'trust-badge-slot' });
    const renderTrustBadge = (isTrusted) => {
      trustBadgeSlot.textContent = '';
      if (isTrusted) trustBadgeSlot.append(h('span', { class: 'badge ok', text: t('trustedBadge') }));
    };
    renderTrustBadge(device.role === 'trusted');
    const presence = device.presence || 'unknown';
    const badgeClass = presence === 'online' ? 'ok' : presence === 'unknown' ? 'warn' : 'off';
    const presenceLabel = presence === 'online' ? t('online') : presence === 'offline' ? t('offline') : t('unknown');
    const name = device.displayName || device.registeredName || device.addressCode;
    const topRight = h('div', { class: 'device-top-right' },
      h('span', { class: 'badge ' + badgeClass, text: presenceLabel }),
      trustBadgeSlot,
      device.statusVisible === false ? h('span', { class: 'badge off', text: t('statusVisible') + ': —' }) : null,
    );
    item.append(
      h('div', { class: 'device-top' },
        h('div', {},
          h('h3', { class: 'device-name', text: name }),
          h('p', { class: 'device-meta' },
            t('addressCode') + ': ' + device.addressCode,
            device.registeredName && device.registeredName !== name ? ' · ' + t('registeredName') + ': ' + device.registeredName : '',
          ),
          h('p', { class: 'device-meta' },
            t('boundAt') + ': ' + fmtDate(device.boundAt),
            ' · ' + (device.lastSeenAt ? t('lastSeen', { time: fmtDate(device.lastSeenAt) }) : t('neverSeen')),
          ),
        ),
        topRight,
      ),
    );

    const aliasInput = h('input', {
      type: 'text',
      maxlength: '40',
      value: device.alias || '',
      placeholder: t('aliasPlaceholder'),
      'aria-label': t('alias'),
    });
    const aliasError = h('div', { class: 'form-error notice error', hidden: true });
    const aliasSave = h('button', { class: 'btn small', type: 'submit', text: t('saveAlias') });
    const aliasForm = h('form', { class: 'device-alias-form', novalidate: true }, aliasInput, aliasSave);
    aliasForm.addEventListener('submit', async (event) => {
      event.preventDefault();
      clearError(aliasError);
      setBusy(aliasSave, true, t('saveAlias'), t('submitting'));
      try {
        await api('/devices/' + encodeURIComponent(device.addressCode), {
          method: 'PATCH',
          body: { alias: aliasInput.value },
        });
        state.dashboardNotice = t('aliasSaved');
        await loadDevices();
        render();
      } catch (err) {
        if (handleAuthFailure(err)) return;
        showError(aliasError, err);
      } finally {
        if (aliasSave.isConnected) setBusy(aliasSave, false, t('saveAlias'), t('submitting'));
      }
    });
    item.append(aliasForm, aliasError);

    // 最新状态：支持原地局部刷新（不清空页面上其他改密/备注草稿）与自定义上报频率（秒/分钟）。
    let currentDevice = device;
    const snapshot = h('div', { class: 'snapshot' });
    const updatedSpan = h('span', { class: 'snapshot-updated-at' });
    const refreshFeedback = h('div', { class: 'snapshot-feedback notice ok', hidden: true });
    const refreshError = h('div', { class: 'form-error notice error', hidden: true });
    const refreshBtn = h('button', {
      class: 'btn small ghost snapshot-refresh-btn',
      type: 'button',
      text: t('refreshNow'),
      dataset: { action: 'refresh-snapshot', addressCode: currentDevice.addressCode },
    });
    snapshot.append(h('div', { class: 'snapshot-head' },
      h('span', { text: t('snapshot') }),
      h('div', { class: 'snapshot-head-right' }, updatedSpan, refreshBtn),
    ));

    const intervalInput = h('input', {
      type: 'number',
      min: '1',
      max: '3600',
      step: 'any',
      class: 'snapshot-report-input',
      'aria-label': t('reportIntervalLabel'),
      inputmode: 'decimal',
    });
    const unitSecOpt = h('option', { value: 'sec', text: t('reportIntervalUnitSec') });
    const unitMinOpt = h('option', { value: 'min', text: t('reportIntervalUnitMin') });
    const unitSelect = h('select', {
      class: 'snapshot-report-unit',
      'aria-label': t('reportIntervalLabel'),
    }, unitSecOpt, unitMinOpt);
    const intervalApply = h('button', {
      class: 'btn small snapshot-interval-apply',
      type: 'submit',
      text: t('reportIntervalApply'),
    });
    const intervalHint = h('p', { class: 'snapshot-report-hint muted' });
    const intervalError = h('div', { class: 'form-error notice error', hidden: true });
    let intervalDirty = false;
    intervalInput.addEventListener('input', () => { intervalDirty = true; });

    function syncIntervalInputs() {
      const raw = Number(currentDevice.reportIntervalSec);
      const sec = Number.isInteger(raw) && raw >= 30 && raw <= 3600 ? raw : 60;
      if (sec % 60 === 0) {
        unitSelect.value = 'min';
        intervalInput.value = String(sec / 60);
      } else {
        unitSelect.value = 'sec';
        intervalInput.value = String(sec);
      }
      intervalDirty = false;
      intervalHint.textContent = currentDevice.statusVisible === false
        ? t('reportIntervalHintHidden')
        : t('reportIntervalHint');
    }

    function paintSnapshotContent() {
      const st = currentDevice.status;
      const hasUpdated = Boolean(st && st.updatedAt);
      updatedSpan.textContent = hasUpdated ? t('updatedAt', { time: fmtDate(st.updatedAt) }) : '';
      const target = snapshotBody;
      target.textContent = '';
      if (st && st.data && typeof st.data === 'object') {
        const rows = snapshotDisplayRows(st.data).map((row) =>
          h('div', { class: 'snapshot-row' }, h('dt', { text: row.label }), h('dd', { text: row.value })),
        );
        target.append(h('dl', { class: 'snapshot-grid' }, rows));
      } else {
        target.append(h('p', { class: 'muted', text: t('snapshotEmpty') }));
      }
      intervalHint.textContent = currentDevice.statusVisible === false
        ? t('reportIntervalHintHidden')
        : t('reportIntervalHint');
    }

    const snapshotBody = h('div', { class: 'snapshot-body' });
    const intervalForm = h('form', { class: 'snapshot-report-bar', novalidate: true },
      h('span', { class: 'snapshot-report-label', text: t('reportIntervalLabel') }),
      intervalInput,
      unitSelect,
      intervalApply,
    );
    snapshot.append(intervalForm, intervalHint, intervalError, refreshFeedback, refreshError, snapshotBody);
    syncIntervalInputs();
    paintSnapshotContent();
    item.append(snapshot);

    refreshBtn.addEventListener('click', async () => {
      clearError(refreshError);
      refreshFeedback.hidden = true;
      setBusy(refreshBtn, true, t('refreshNow'), t('refreshing'));
      try {
        await loadDevices();
        const fresh = (state.devices || []).find((d) => d.addressCode === currentDevice.addressCode);
        if (fresh) currentDevice = fresh;
        paintSnapshotContent();
        if (!intervalDirty) syncIntervalInputs();
        refreshFeedback.textContent = t('snapshotRefreshedAt', { time: fmtDate(Date.now()) });
        refreshFeedback.hidden = false;
      } catch (err) {
        if (handleAuthFailure(err)) return;
        showError(refreshError, err);
      } finally {
        if (refreshBtn.isConnected) setBusy(refreshBtn, false, t('refreshNow'), t('refreshing'));
      }
    });

    intervalForm.addEventListener('submit', async (event) => {
      event.preventDefault();
      clearError(intervalError);
      refreshFeedback.hidden = true;
      const rawText = String(intervalInput.value == null ? '' : intervalInput.value).trim();
      const num = Number(rawText);
      const factor = unitSelect.value === 'min' ? 60 : 1;
      const sec = rawText !== '' && Number.isFinite(num) ? num * factor : NaN;
      if (!Number.isInteger(sec) || sec < 30 || sec > 3600) {
        const invalid = new Error('invalid_report_interval');
        invalid.code = 'invalid_report_interval';
        showError(intervalError, invalid);
        return;
      }
      setBusy(intervalApply, true, t('reportIntervalApply'), t('submitting'));
      try {
        const res = await api('/devices/' + encodeURIComponent(currentDevice.addressCode) + '/report-interval', {
          method: 'PATCH',
          body: { reportIntervalSec: sec },
        });
        const saved = res && Number(res.reportIntervalSec);
        currentDevice.reportIntervalSec = Number.isInteger(saved) ? saved : sec;
        const inState = (state.devices || []).find((d) => d.addressCode === currentDevice.addressCode);
        if (inState) inState.reportIntervalSec = currentDevice.reportIntervalSec;
        syncIntervalInputs();
        refreshFeedback.textContent = t('reportIntervalSaved');
        refreshFeedback.hidden = false;
      } catch (err) {
        if (handleAuthFailure(err)) return;
        showError(intervalError, err);
      } finally {
        if (intervalApply.isConnected) setBusy(intervalApply, false, t('reportIntervalApply'), t('submitting'));
      }
    });

    // 可信设备授予 / 取消（收紧后）：必须网页会话 + 当前密码（+已开启 TOTP），
    // 已有其他可信设备时还要经 428 由可信设备批准；成功后局部更新本卡片，不冲掉其他表单草稿。
    const initiallyTrusted = device.role === 'trusted';
    const trustOpenBtn = h('button', {
      class: initiallyTrusted ? 'btn danger small' : 'btn small',
      type: 'button',
      text: initiallyTrusted ? t('trustRemoveButton') : t('trustMakeButton'),
    });
    trustOpenBtn.dataset.action = 'toggle-trust-editor';
    const trustHint = h('p', {
      class: 'muted trust-hint',
      text: initiallyTrusted ? t('trustHintRemove') : t('trustHintEnable'),
    });
    const trustPw = textInput('trustPassword', 'password', 'current-password', '');
    const trustCode =
      state.me && state.me.totpEnabled
        ? textInput('trustCode', 'text', 'one-time-code', '')
        : null;
    const trustError = h('div', { class: 'form-error notice error', hidden: true });
    const trustOk = h('div', { class: 'form-error notice ok', hidden: true });
    const trustSubmit = h('button', {
      class: 'btn small primary',
      type: 'submit',
      text: t('trustSubmit'),
    });
    const trustClose = h('button', { class: 'btn ghost small', type: 'button', text: t('cancel') });
    const trustForm = h(
      'form',
      { class: 'trust-editor-form', novalidate: true, hidden: true },
      trustHint,
      field(t('currentPassword'), trustPw),
      trustCode ? field(t('totpOrRecovery'), trustCode) : null,
      trustError,
      h('div', { class: 'actions' }, trustSubmit, trustClose),
    );
    trustForm.dataset.trustFor = device.addressCode;
    trustOpenBtn.addEventListener('click', () => {
      trustForm.hidden = !trustForm.hidden;
      clearError(trustError);
    });
    trustClose.addEventListener('click', () => {
      trustForm.hidden = true;
      clearError(trustError);
    });
    trustForm.addEventListener('submit', async (event) => {
      event.preventDefault();
      clearError(trustError);
      trustOk.hidden = true;
      const wantTrusted = device.role !== 'trusted';
      setBusy(trustSubmit, true, t('trustSubmit'), t('submitting'));
      try {
        const res = await runWithTrustedConfirmation(
          (confirmationId) =>
            api('/devices/' + encodeURIComponent(device.addressCode) + '/trust', {
              method: 'POST',
              body: {
                trusted: wantTrusted,
                password: trustPw.value,
                code: trustCode ? trustCode.value : undefined,
                ...(confirmationId ? { confirmationId } : {}),
              },
            }),
          trustError,
        );
        const nextTrusted = Boolean(res && res.trusted);
        device.role = (res && res.role) || (nextTrusted ? 'trusted' : 'owner');
        const inState = (state.devices || []).find((d) => d.addressCode === device.addressCode);
        if (inState) inState.role = device.role;
        renderTrustBadge(nextTrusted);
        trustOpenBtn.textContent = nextTrusted ? t('trustRemoveButton') : t('trustMakeButton');
        trustOpenBtn.className = nextTrusted ? 'btn danger small' : 'btn small';
        trustHint.textContent = nextTrusted ? t('trustHintRemove') : t('trustHintEnable');
        trustPw.value = '';
        if (trustCode) trustCode.value = '';
        trustForm.hidden = true;
        trustOk.textContent = t('trustSaved');
        trustOk.hidden = false;
      } catch (err) {
        if (err && err.handled) return;
        if (handleAuthFailure(err)) return;
        showError(trustError, err);
      } finally {
        if (trustSubmit.isConnected) setBusy(trustSubmit, false, t('trustSubmit'), t('submitting'));
      }
    });
    item.append(
      h('div', { class: 'actions trust-actions' }, trustOpenBtn),
      trustOk,
      trustForm,
    );

    const unbindBtn = h('button', { class: 'btn danger small', type: 'button', text: t('unbind') });
    unbindBtn.addEventListener('click', async () => {
      if (!window.confirm(t('unbindConfirm'))) return;
      unbindBtn.disabled = true;
      try {
        await api('/devices/' + encodeURIComponent(device.addressCode), { method: 'DELETE' });
        state.dashboardNotice = t('unbound');
        await loadDevices();
        render();
      } catch (err) {
        if (handleAuthFailure(err)) return;
        dashboardNoticeRef.textContent = errorText(err);
        dashboardNoticeRef.className = 'notice error';
        dashboardNoticeRef.hidden = false;
        unbindBtn.disabled = false;
      }
    });
    item.append(h('div', { class: 'actions' }, unbindBtn));
    return item;
  }

  function buildArchiveCard() {
    const card = h('section', { class: 'card' },
      h('h2', { class: 'section-title', text: t('archiveTitle') }),
    );
    if (state.archiveLoadError) {
      card.append(
        notice(errorText(state.archiveLoadError), 'error'),
        h('div', { class: 'actions' },
          h('button', {
            class: 'btn small', type: 'button', text: t('retry'),
            on: { click: async () => { await loadArchiveStatus(); render(); } },
          }),
        ),
      );
      return card;
    }
    const st = state.archiveStatus;
    if (!st) {
      card.append(h('p', { class: 'section-sub', text: t('loading') }));
      return card;
    }
    card.append(h('p', { class: 'section-sub', text: t('archivePrivacyHint', { days: st.retentionDays }) }));
    if (!st.unlocked) {
      card.append(h('p', { class: 'muted', text: t('archiveLockedHint') }));
      if (!st.total) card.append(notice(t('archiveDeviceOff'), 'warn'));
      const errBox = h('div', { class: 'form-error notice error', hidden: true });

      // 解锁有效期：5 分钟–24 小时可调（默认 15 分钟），只在本轮验证解锁时生效，选过的值记在本机。
      if (state.archiveTtlValue === null) {
        const savedTtl = readSavedArchiveTtl();
        state.archiveTtlValue = savedTtl.value;
        state.archiveTtlUnit = savedTtl.unit;
      }
      const ttlInput = h('input', {
        id: uid('in'),
        name: 'archiveTtlValue',
        type: 'number',
        inputmode: 'numeric',
        min: String(ARCHIVE_TTL_MIN_MINUTES),
        max: String(ARCHIVE_TTL_MAX_MINUTES),
        step: '1',
        class: 'archive-ttl-input',
        value: state.archiveTtlValue,
      });
      const ttlUnit = h('select', { class: 'archive-ttl-unit', name: 'archiveTtlUnit' },
        h('option', { value: 'min', text: t('archiveTtlUnitMin') }),
        h('option', { value: 'hour', text: t('archiveTtlUnitHour') }),
      );
      ttlUnit.value = state.archiveTtlUnit;
      ttlInput.addEventListener('input', () => { state.archiveTtlValue = String(ttlInput.value); });
      ttlUnit.addEventListener('change', () => { state.archiveTtlUnit = ttlUnit.value; });
      const readTtlMinutes = () => {
        const minutes = archiveTtlToMinutes(ttlInput.value, ttlUnit.value);
        if (minutes === null) {
          const invalid = new Error('invalid_archive_ttl');
          invalid.code = 'invalid_archive_ttl';
          showError(errBox, invalid);
          return null;
        }
        return minutes;
      };
      card.append(
        h('div', { class: 'archive-ttl-bar' },
          h('label', { class: 'archive-ttl-label', for: ttlInput.id, text: t('archiveTtlLabel') }),
          ttlInput,
          ttlUnit,
        ),
        h('p', { class: 'muted archive-ttl-hint', text: t('archiveTtlHint') }),
      );

      // 邮箱验证码方式
      if (st.mailConfigured) {
        const codeInput = textInput('archiveEmailCode', 'text', 'one-time-code', t('archiveEmailCodePlaceholder'));
        codeInput.maxLength = 6;
        const sendBtn = h('button', { class: 'btn small', type: 'button', text: t('archiveSendCode') });
        sendBtn.addEventListener('click', async () => {
          clearError(errBox);
          setBusy(sendBtn, true, t('archiveSendCode'), t('submitting'));
          try {
            await api('/archive/unlock', { method: 'POST', body: { method: 'email' } });
            state.archiveCooldownUntil = Date.now() + 60000;
            state.dashboardNotice = t('archiveCodeSent');
            render();
          } catch (err) {
            if (handleAuthFailure(err)) return;
            showError(errBox, err);
            if (sendBtn.isConnected) setBusy(sendBtn, false, t('archiveSendCode'), t('submitting'));
          }
        });
        const unlockBtn = h('button', { class: 'btn small primary', type: 'submit', text: t('archiveUnlock') });
        const emailForm = h('form', { class: 'archive-email-form', novalidate: true },
          h('div', { class: 'actions' }, sendBtn),
          field(t('archiveCode'), codeInput),
          h('div', { class: 'actions end' }, unlockBtn),
        );
        emailForm.addEventListener('submit', async (event) => {
          event.preventDefault();
          clearError(errBox);
          const ttlMinutes = readTtlMinutes();
          if (ttlMinutes === null) return;
          setBusy(unlockBtn, true, t('archiveUnlock'), t('submitting'));
          try {
            await api('/archive/unlock', {
              method: 'POST',
              body: { method: 'email', code: codeInput.value.trim(), ttlMinutes },
            });
            rememberArchiveTtl(ttlInput.value, ttlUnit.value);
            await loadArchiveStatus();
            state.dashboardNotice = t('archiveUnlockedNotice');
            render();
          } catch (err) {
            if (handleAuthFailure(err)) return;
            showError(errBox, err);
          } finally {
            if (unlockBtn.isConnected) setBusy(unlockBtn, false, t('archiveUnlock'), t('submitting'));
          }
        });
        card.append(emailForm);
      } else {
        card.append(notice(t('archiveNoMail'), 'warn'));
      }

      // TOTP 方式
      if (st.totpEnabled) {
        const totpInput = textInput('archiveTotpCode', 'text', 'one-time-code', t('archiveTotpCodePlaceholder'));
        const totpBtn = h('button', { class: 'btn small primary', type: 'submit', text: t('archiveTotpUnlock') });
        const totpForm = h('form', { class: 'archive-totp-form', novalidate: true },
          field(t('twofaCode'), totpInput),
          h('div', { class: 'actions end' }, totpBtn),
        );
        totpForm.addEventListener('submit', async (event) => {
          event.preventDefault();
          clearError(errBox);
          const ttlMinutes = readTtlMinutes();
          if (ttlMinutes === null) return;
          setBusy(totpBtn, true, t('archiveTotpUnlock'), t('submitting'));
          try {
            await api('/archive/unlock', {
              method: 'POST',
              body: { method: 'totp', code: totpInput.value.trim(), ttlMinutes },
            });
            rememberArchiveTtl(ttlInput.value, ttlUnit.value);
            await loadArchiveStatus();
            state.dashboardNotice = t('archiveUnlockedNotice');
            render();
          } catch (err) {
            if (handleAuthFailure(err)) return;
            showError(errBox, err);
          } finally {
            if (totpBtn.isConnected) setBusy(totpBtn, false, t('archiveTotpUnlock'), t('submitting'));
          }
        });
        card.append(totpForm);
      }
      card.append(errBox);
      return card;
    }

    const lockBtn = h('button', { class: 'btn small', type: 'button', text: t('archiveLock') });
    lockBtn.addEventListener('click', async () => {
      lockBtn.disabled = true;
      try {
        await api('/archive/lock', { method: 'POST', body: {} });
      } catch (err) {
        if (handleAuthFailure(err)) return;
      }
      state.archiveItems = null;
      await loadArchiveStatus();
      // 重新锁定后回到解锁表单：清掉本次输入态，让表单按记住的偏好（localStorage）回填
      state.archiveTtlValue = null;
      state.archiveTtlUnit = 'min';
      render();
    });
    const refreshBtn = h('button', {
      class: 'btn small archive-refresh-btn',
      type: 'button',
      dataset: { action: 'refresh-archive' },
      text: t('refreshNow'),
    });
    const remainingEl = h('span', { class: 'archive-remaining' });
    const expiresEl = h('span', { class: 'archive-expires-at' });
    const feedback = h('div', { class: 'notice ok archive-feedback', hidden: true });
    const refreshError = h('div', { class: 'form-error notice error', hidden: true });
    const deleteError = h('div', { class: 'form-error notice error', hidden: true });
    const listHost = h('div', { class: 'archive-list-host' });

    const paintArchiveStatus = () => {
      const cur = state.archiveStatus || {};
      expiresEl.textContent = fmtDate(cur.expiresAt);
      startArchiveTicker(remainingEl);
    };
    const paintArchiveList = () => {
      const items = state.archiveItems || [];
      listHost.textContent = '';
      if (items.length === 0) {
        listHost.append(h('div', { class: 'empty', text: t('archiveEmpty') }));
        return;
      }
      const list = h('div', { class: 'archive-list' });
      for (const it of items) {
        const delBtn = h('button', { class: 'btn danger small', type: 'button', text: t('archiveDelete') });
        delBtn.addEventListener('click', async () => {
          if (!window.confirm(t('archiveDeleteConfirm'))) return;
          delBtn.disabled = true;
          clearError(deleteError);
          try {
            await api('/archive/' + encodeURIComponent(String(it.id)), { method: 'DELETE' });
            await loadArchiveStatus();
            state.dashboardNotice = t('archiveDeleted');
            render();
          } catch (err) {
            if (handleAuthFailure(err)) return;
            showError(deleteError, err);
            if (delBtn.isConnected) delBtn.disabled = false;
          }
        });
        list.append(h('article', { class: 'archive-item' },
          h('div', { class: 'device-top' },
            h('div', {},
              h('h3', { class: 'device-name', text: it.title || it.appName || t('archiveBodyEmpty') }),
              h('p', { class: 'device-meta', text: t('archiveDeviceMeta', {
                app: it.appName || it.packageName || '—',
                device: it.deviceName || it.addressCode,
                time: fmtDate(it.postedAt || it.receivedAt),
              }) }),
            ),
            delBtn,
          ),
          h('div', { class: 'archive-body', text: it.body || t('archiveBodyEmpty') }),
        ));
      }
      listHost.append(list);
    };
    refreshBtn.addEventListener('click', async () => {
      clearError(refreshError);
      deleteError.hidden = true;
      feedback.hidden = true;
      setBusy(refreshBtn, true, t('refreshNow'), t('refreshing'));
      try {
        await loadArchiveStatus();
        if (state.view !== 'dashboard') return;
        if (state.archiveLoadError || !state.archiveStatus) {
          render();
          return;
        }
        if (!state.archiveStatus.unlocked) {
          state.dashboardNotice = t('archiveUnlockExpired');
          render();
          return;
        }
        paintArchiveStatus();
        paintArchiveList();
        const count = (state.archiveItems || []).length;
        feedback.textContent = count
          ? t('archiveRefreshedCount', { count })
          : t('archiveRefreshedEmpty');
        feedback.hidden = false;
      } catch (err) {
        if (handleAuthFailure(err)) return;
        showError(refreshError, err);
      } finally {
        if (refreshBtn.isConnected) setBusy(refreshBtn, false, t('refreshNow'), t('refreshing'));
      }
    });
    card.append(
      h('div', { class: 'archive-status-bar' },
        h('div', { class: 'archive-status-main' },
          h('span', { class: 'badge ok', text: t('archiveUnlocked') }),
          h('span', { class: 'archive-validity' },
            h('span', { class: 'archive-validity-item' },
              h('span', { class: 'archive-validity-label', text: t('archiveTimeLeftLabel') }),
              remainingEl,
            ),
            h('span', { class: 'archive-validity-item' },
              h('span', { class: 'archive-validity-label', text: t('archiveExpiresAtLabel') }),
              expiresEl,
            ),
          ),
        ),
        h('div', { class: 'archive-status-actions' }, refreshBtn, lockBtn),
      ),
      feedback,
      refreshError,
      deleteError,
      listHost,
    );
    paintArchiveStatus();
    paintArchiveList();
    return card;
  }

  function buildQuickRequestsCard() {
    const card = h('section', { class: 'card' },
      h('h2', { class: 'section-title', text: t('quickTitle') }),
      h('p', { class: 'section-sub', text: t('quickHint') }),
    );
    if (state.requestsError) card.append(notice(errorText(state.requestsError), 'error'));
    const devices = state.devices || [];
    if (devices.length < 2) {
      card.append(notice(t('quickNeedDevices'), 'warn'));
    } else {
      const senderSel = h('select', { id: uid('qs'), name: 'senderAddressCode' });
      const targetSel = h('select', { id: uid('qt'), name: 'targetAddressCode' });
      for (const device of devices) {
        const label = (device.displayName || device.addressCode) + ' · ' + device.addressCode;
        senderSel.append(h('option', { value: device.addressCode, text: label }));
        targetSel.append(h('option', { value: device.addressCode, text: label }));
      }
      senderSel.value = devices[0].addressCode;
      targetSel.value = devices[1].addressCode;

      const kindSel = h('select', { id: uid('qk'), name: 'kind' },
        h('option', { value: 'message', text: t('quickKindMessage') }),
        h('option', { value: 'l1', text: t('quickKindL1') }),
      );
      const textEl = h('textarea', {
        id: uid('qx'), name: 'text', rows: '3', maxlength: '2000', required: true,
        placeholder: t('quickText'),
      });
      const itemSel = h('select', { id: uid('qi'), name: 'item' });
      for (const item of ['battery:get', 'temperature:get', 'signal:get', 'network:get', 'device:info', 'storage:get']) {
        itemSel.append(h('option', { value: item, text: item }));
      }
      const textWrap = field(t('quickText'), textEl);
      const itemWrap = field(t('quickItem'), itemSel);
      itemWrap.hidden = true;
      kindSel.addEventListener('change', () => {
        const isL1 = kindSel.value === 'l1';
        textWrap.hidden = isL1;
        itemWrap.hidden = !isL1;
        textEl.required = !isL1;
      });
      const errorBox = h('div', { class: 'form-error notice error', hidden: true });
      const submit = h('button', { class: 'btn small primary', type: 'submit', text: t('quickSubmit') });
      const form = h('form', { novalidate: true },
        h('div', { class: 'quick-grid' },
          field(t('quickSender'), senderSel),
          field(t('quickTarget'), targetSel),
          field(t('quickKind'), kindSel),
        ),
        textWrap,
        itemWrap,
        errorBox,
        h('div', { class: 'actions end' }, submit),
      );
      form.addEventListener('submit', async (event) => {
        event.preventDefault();
        clearError(errorBox);
        const kind = kindSel.value;
        const body = {
          senderAddressCode: senderSel.value,
          targetAddressCode: targetSel.value,
          kind,
        };
        if (kind === 'message') body.text = textEl.value;
        else body.item = itemSel.value;
        setBusy(submit, true, t('quickSubmit'), t('submitting'));
        try {
          await api('/requests', { method: 'POST', body });
          if (kind === 'message') textEl.value = '';
          state.dashboardNotice = t('quickSent');
          await loadRequests();
          render();
        } catch (err) {
          if (handleAuthFailure(err)) return;
          showError(errorBox, err);
        } finally {
          if (submit.isConnected) setBusy(submit, false, t('quickSubmit'), t('submitting'));
        }
      });
      card.append(form);
    }

    const refreshBtn = h('button', { class: 'btn small', type: 'button', text: t('quickRefresh') });
    refreshBtn.addEventListener('click', async () => {
      await loadRequests();
      updateQuickRequestsListInPlace();
    });
    card.append(h('div', { class: 'actions' }, refreshBtn));
    const listHost = h('div', { class: 'quick-requests-list-host' });
    quickRequestsListEl = listHost;
    fillQuickRequestsList(listHost);
    card.append(listHost);
    return card;
  }

  function fillQuickRequestsList(container) {
    if (!container) return;
    container.textContent = '';
    const requests = state.requests || [];
    if (requests.length === 0) {
      container.append(h('div', { class: 'empty', text: t('quickNoRequests') }));
      return;
    }
    const statusLabels = {
      pending: t('quickStatusPending'),
      dispatched: t('quickStatusDispatched'),
      completed: t('quickStatusCompleted'),
      failed: t('quickStatusFailed'),
    };
    const list = h('div', { class: 'archive-list' });
    for (const req of requests) {
      const status = req.status || 'pending';
      const badgeClass = status === 'completed' ? 'ok' : status === 'failed' ? 'off' : 'warn';
      const payload = req.payload || {};
      const headText = req.kind === 'l1' ? (payload.item || '') : (payload.text || '');
      const resultText = req.result ? JSON.stringify(req.result) : '';
      list.append(h('article', { class: 'archive-item' },
        h('div', { class: 'device-top' },
          h('div', {},
            h('h3', { class: 'device-name', text: headText }),
            h('p', { class: 'device-meta', text: `${req.senderAddressCode || ''} → ${req.targetAddressCode || ''} · ${fmtDate(req.updatedAt || req.createdAt)}` }),
          ),
          h('span', { class: 'badge ' + badgeClass, text: statusLabels[status] || status }),
        ),
        resultText ? h('div', { class: 'archive-body', text: t('quickResult') + ': ' + resultText }) : null,
        req.errorCode ? h('div', { class: 'archive-body', text: t('quickErrorCode') + ': ' + req.errorCode }) : null,
      ));
    }
    container.append(list);
  }

  function updateQuickRequestsListInPlace() {
    if (state.view !== 'dashboard') return false;
    if (!quickRequestsListEl || !app.contains(quickRequestsListEl)) return false;
    fillQuickRequestsList(quickRequestsListEl);
    return true;
  }

  function renderDashboard() {
    const root = h('div');
    const logoutBtn = h('button', { class: 'btn ghost small', type: 'button', text: t('logout') });
    logoutBtn.addEventListener('click', async () => {
      setBusy(logoutBtn, true, t('logout'), t('loggingOut'));
      try {
        await api('/logout', { method: 'POST', body: {} });
      } catch (_) {
        /* 登出失败也回到登录页 */
      }
      goLogin(null);
    });
    root.append(
      h('div', { class: 'dash-head' },
        h('div', { class: 'dash-head-main' },
          buildAvatar('md', () => {
            if (state.me) state.me = Object.assign({}, state.me, { hasAvatar: false });
          }),
          h('div', {},
            h('h1', { text: t('greeting', { username: state.me.username }) }),
            h('p', { text: t('greetingSub') }),
          ),
        ),
        logoutBtn,
      ),
    );
    if (state.dashboardNotice) {
      root.append(notice(state.dashboardNotice, 'ok'));
      state.dashboardNotice = null;
    }

    // 账号信息
    let avatarResetBtn = null;
    const markAvatarMissing = () => {
      if (state.me) state.me = Object.assign({}, state.me, { hasAvatar: false });
      if (avatarResetBtn) avatarResetBtn.hidden = true;
    };
    const avatarError = h('div', { class: 'form-error notice error', hidden: true });
    const avatarFileInput = h('input', {
      type: 'file',
      accept: 'image/jpeg,image/png,image/webp',
      hidden: true,
      class: 'avatar-file-input',
    });
    const avatarChangeBtn = h('button', {
      class: 'btn small primary',
      type: 'button',
      text: t('avatarChange'),
    });
    avatarResetBtn = h('button', {
      class: 'btn ghost small avatar-reset-btn',
      type: 'button',
      text: t('avatarReset'),
      hidden: !avatarHasImage(state.me),
    });
    const avatarRow = h('div', { id: 'accountAvatarRow', class: 'avatar-row' },
      buildAvatar('lg', markAvatarMissing),
      h('div', { class: 'avatar-copy' },
        h('strong', { class: 'avatar-label', text: t('avatar') }),
        h('p', { class: 'avatar-hint', text: t('avatarHint') }),
      ),
      h('div', { class: 'avatar-actions' }, avatarChangeBtn, avatarResetBtn),
      avatarFileInput,
    );
    avatarChangeBtn.addEventListener('click', () => {
      if (!avatarChangeBtn.disabled) avatarFileInput.click();
    });
    avatarFileInput.addEventListener('change', () => {
      const file = avatarFileInput.files && avatarFileInput.files[0];
      avatarFileInput.value = '';
      if (!file) return;
      void uploadAvatarFile(file, avatarChangeBtn, avatarResetBtn, avatarFileInput, avatarError);
    });
    avatarResetBtn.addEventListener('click', () => {
      void resetAvatar(avatarResetBtn, avatarChangeBtn, avatarFileInput, avatarError);
    });

    const infoCard = h('section', { class: 'card account-info-card' },
      h('h2', { class: 'section-title', text: t('accountInfo') }),
      avatarRow,
      avatarError,
      h('dl', { class: 'kv' },
        h('dt', { text: t('usernameLabel') }), h('dd', { text: state.me.username }),
        h('dt', { text: t('emailLabel') }), h('dd', { text: state.me.email }),
        h('dt', { text: t('createdAt') }), h('dd', { text: fmtDate(state.me.createdAt) }),
        h('dt', { text: t('verified') }), h('dd', {}, h('span', { class: 'badge ok', text: state.me.emailVerified ? t('verified') : t('disabled') })),
        h('dt', { text: t('twofaStatus') }), h('dd', {}, h('span', { class: 'badge ' + (state.me.totpEnabled ? 'ok' : 'off'), text: state.me.totpEnabled ? t('enabled') : t('disabled') })),
      ),
    );
    root.append(infoCard);

    // 安全设置
    const security = h('section', { class: 'card security-card' }, h('h2', { class: 'section-title', text: t('security') }));
    const securityGrid = h('div', { class: 'security-grid' + (state.totpSetup ? ' setup-open' : '') });

    if (state.recoveryCodes && state.recoveryCodes.length) {
      const codesBox = h('div', { class: 'recovery-box' });
      const codesEl = h('div', { class: 'recovery-codes' });
      for (const code of state.recoveryCodes) codesEl.append(h('code', { text: code }));
      const copyBtn = h('button', { class: 'btn small', type: 'button', text: t('copyCodes') });
      copyBtn.addEventListener('click', async () => {
        try {
          await navigator.clipboard.writeText(state.recoveryCodes.join('\n'));
          copyBtn.textContent = t('copied');
        } catch (_) {
          copyBtn.textContent = t('copyCodes');
        }
      });
      const savedBtn = h('button', {
        class: 'btn small primary',
        type: 'button',
        text: t('savedCodes'),
        on: { click: () => { state.recoveryCodes = null; render(); } },
      });
      codesBox.append(
        h('h3', { text: t('recoveryTitle') }),
        h('p', { class: 'muted', text: t('recoveryHint') }),
        codesEl,
        h('div', { class: 'actions' }, copyBtn, savedBtn),
      );
      security.append(codesBox);
    }
    security.append(securityGrid);

    // 修改密码
    const pwCurrent = textInput('currentPassword', 'password', 'current-password', '');
    const pwNew = textInput('newPassword', 'password', 'new-password', '');
    const pwConfirm = textInput('newPasswordConfirm', 'password', 'new-password', '');
    const pwError = h('div', { class: 'form-error notice error', hidden: true });
    const pwSuccess = h('div', { class: 'form-error notice ok', hidden: true });
    const pwSubmit = h('button', { class: 'btn small primary', type: 'submit', text: t('savePassword') });
    const pwForm = h('form', { novalidate: true },
      field(t('currentPassword'), pwCurrent),
      field(t('newPassword'), pwNew, t('passwordHint')),
      field(t('confirmPassword'), pwConfirm),
      pwError,
      pwSuccess,
      h('div', { class: 'actions end' }, pwSubmit),
    );
    pwForm.addEventListener('submit', async (event) => {
      event.preventDefault();
      clearError(pwError);
      pwSuccess.hidden = true;
      if (pwNew.value !== pwConfirm.value) {
        pwError.textContent = t('passwordMismatch');
        pwError.hidden = false;
        return;
      }
      setBusy(pwSubmit, true, t('savePassword'), t('submitting'));
      try {
        await runWithTrustedConfirmation(
          (confirmationId) => api('/password/change', {
            method: 'POST',
            body: {
              currentPassword: pwCurrent.value,
              newPassword: pwNew.value,
              ...(confirmationId ? { confirmationId } : {}),
            },
          }),
          pwError,
        );
        pwCurrent.value = '';
        pwNew.value = '';
        pwConfirm.value = '';
        pwSuccess.textContent = t('passwordChanged');
        pwSuccess.hidden = false;
      } catch (err) {
        if (handleAuthFailure(err)) return;
        if (err && err.handled) return;
        showError(pwError, err);
      } finally {
        if (pwSubmit.isConnected) setBusy(pwSubmit, false, t('savePassword'), t('submitting'));
      }
    });
    const pwBlock = h('div', { class: 'sub-block security-cell' },
      h('h3', { text: t('changePassword') }),
      pwForm,
    );

    // 二步验证
    const totpBlock = h('div', { class: 'sub-block security-cell' + (state.totpSetup ? ' span-all' : '') },
      h('h3', { text: t('twofa') }),
    );
    if (!state.me.totpEnabled) {
      if (!state.totpSetup) {
        const setupBtn = h('button', { class: 'btn small', type: 'button', text: t('enableTotp') });
        const setupError = h('div', { class: 'form-error notice error', hidden: true });
        setupBtn.addEventListener('click', async () => {
          clearError(setupError);
          setBusy(setupBtn, true, t('enableTotp'), t('submitting'));
          try {
            const data = await api('/totp/setup', { method: 'POST', body: {} });
            state.totpSetup = data;
            render();
          } catch (err) {
            if (handleAuthFailure(err)) return;
            showError(setupError, err);
            if (setupBtn.isConnected) setBusy(setupBtn, false, t('enableTotp'), t('submitting'));
          }
        });
        totpBlock.append(
          h('p', { class: 'section-sub totp-status-line' }, h('span', { class: 'badge off', text: t('disabled') })),
          h('p', { class: 'muted totp-desc', text: t('twofaDesc') }),
          setupBtn,
          setupError,
        );
      } else {
        const setup = state.totpSetup;
        const enableCode = textInput('totpCode', 'text', 'one-time-code', '');
        const enableError = h('div', { class: 'form-error notice error', hidden: true });
        const enableBtn = h('button', { class: 'btn small primary', type: 'submit', text: t('enableTotp') });
        const cancelBtn = h('button', {
          class: 'btn small',
          type: 'button',
          text: t('cancel'),
          on: { click: () => { state.totpSetup = null; render(); } },
        });
        const enableForm = h('form', { novalidate: true },
          field(t('twofaCode'), enableCode),
          enableError,
          h('div', { class: 'actions' }, enableBtn, cancelBtn),
        );
        enableForm.addEventListener('submit', async (event) => {
          event.preventDefault();
          clearError(enableError);
          setBusy(enableBtn, true, t('enableTotp'), t('submitting'));
          try {
            const data = await api('/totp/enable', {
              method: 'POST',
              body: { code: enableCode.value },
            });
            state.totpSetup = null;
            state.recoveryCodes = data.recoveryCodes || [];
            state.dashboardNotice = t('totpEnabledDone');
            await refreshMe();
            render();
          } catch (err) {
            if (handleAuthFailure(err)) return;
            showError(enableError, err);
          } finally {
            if (enableBtn.isConnected) setBusy(enableBtn, false, t('enableTotp'), t('submitting'));
          }
        });
        const setupGrid = h('div', { class: 'totp-setup' },
          h('div', { class: 'qr-box' }, h('img', { src: setup.qrCodeDataUrl, alt: t('totpQrAlt') })),
          h('div', {},
            h('p', { class: 'muted', text: t('twofaSetupHint') }),
            h('p', { class: 'secret-line' }, t('totpSecret'), h('span', { class: 'mono', text: setup.secret })),
            enableForm,
          ),
        );
        totpBlock.append(setupGrid);
      }
    } else {
      const disablePass = textInput('password', 'password', 'current-password', '');
      const disableError = h('div', { class: 'form-error notice error', hidden: true });
      const disableBtn = h('button', { class: 'btn small danger', type: 'submit', text: t('confirmDisable') });
      const disableForm = h('form', { novalidate: true },
        field(t('currentPassword'), disablePass, t('disableTotpHint')),
        disableError,
        h('div', { class: 'actions end' }, disableBtn),
      );
      disableForm.addEventListener('submit', async (event) => {
        event.preventDefault();
        clearError(disableError);
        setBusy(disableBtn, true, t('confirmDisable'), t('submitting'));
        try {
          await runWithTrustedConfirmation(
            (confirmationId) => api('/totp/disable', {
              method: 'POST',
              body: { password: disablePass.value, ...(confirmationId ? { confirmationId } : {}) },
            }),
            disableError,
          );
          state.recoveryCodes = null;
          state.totpSetup = null;
          state.dashboardNotice = t('totpDisabledDone');
          await refreshMe();
          render();
        } catch (err) {
          if (handleAuthFailure(err)) return;
          if (err && err.handled) return;
          showError(disableError, err);
          if (disableBtn.isConnected) setBusy(disableBtn, false, t('confirmDisable'), t('submitting'));
        }
      });
      const recoverCode = textInput('totpRecoveryCode', 'text', 'one-time-code', '');
      const recoverError = h('div', { class: 'form-error notice error', hidden: true });
      const recoverBtn = h('button', { class: 'btn small primary', type: 'submit', text: t('recoveryRecoverBtn') });
      const recoverForm = h('form', { class: 'totp-recover-form', novalidate: true },
        field(t('totpRecoverCodeLabel'), recoverCode, t('recoveryRecoverHint')),
        recoverError,
        h('div', { class: 'actions end' }, recoverBtn),
      );
      recoverForm.addEventListener('submit', async (event) => {
        event.preventDefault();
        clearError(recoverError);
        setBusy(recoverBtn, true, t('recoveryRecoverBtn'), t('submitting'));
        try {
          const data = await api('/totp/recovery-codes/regenerate', {
            method: 'POST',
            body: { code: recoverCode.value },
          });
          state.recoveryCodes = data.recoveryCodes || [];
          state.dashboardNotice = t('recoveryCodesRegeneratedDone');
          render();
        } catch (err) {
          if (handleAuthFailure(err)) return;
          showError(recoverError, err);
          if (recoverBtn.isConnected) setBusy(recoverBtn, false, t('recoveryRecoverBtn'), t('submitting'));
        }
      });
      totpBlock.append(
        h('p', { class: 'section-sub' }, h('span', { class: 'badge ok', text: t('enabled') })),
        disableForm,
        h('div', { class: 'totp-recover' },
          h('h4', { text: t('recoveryRecoverTitle') }),
          recoverForm,
        ),
      );
    }

    // 更换邮箱
    const newEmail = textInput('newEmail', 'email', 'email', '');
    const emailPassword = textInput('password', 'password', 'current-password', '');
    const emailCode = state.me.totpEnabled ? textInput('code', 'text', 'one-time-code', '') : null;
    const emailError = h('div', { class: 'form-error notice error', hidden: true });
    const emailSuccess = h('div', { class: 'form-error notice ok', hidden: true });
    const emailSubmit = h('button', { class: 'btn small primary', type: 'submit', text: t('requestChange') });
    const emailForm = h('form', { novalidate: true },
      field(t('newEmail'), newEmail, t('changeEmailHint')),
      field(t('currentPassword'), emailPassword),
      emailCode ? field(t('totpOrRecovery'), emailCode) : null,
      emailError,
      emailSuccess,
      h('div', { class: 'actions end' }, emailSubmit),
    );
    emailForm.addEventListener('submit', async (event) => {
      event.preventDefault();
      clearError(emailError);
      emailSuccess.hidden = true;
      setBusy(emailSubmit, true, t('requestChange'), t('submitting'));
      try {
        const data = await runWithTrustedConfirmation(
          (confirmationId) => api('/email/change/request', {
            method: 'POST',
            body: {
              newEmail: newEmail.value,
              password: emailPassword.value,
              code: emailCode ? emailCode.value : undefined,
              ...(confirmationId ? { confirmationId } : {}),
            },
          }),
          emailError,
        );
        newEmail.value = '';
        emailPassword.value = '';
        if (emailCode) emailCode.value = '';
        emailSuccess.textContent = data.message || t('changeRequested');
        emailSuccess.hidden = false;
      } catch (err) {
        if (handleAuthFailure(err)) return;
        if (err && err.handled) return;
        showError(emailError, err);
      } finally {
        if (emailSubmit.isConnected) setBusy(emailSubmit, false, t('requestChange'), t('submitting'));
      }
    });
    const emailBlock = h('div', { class: 'sub-block security-cell' }, h('h3', { text: t('changeEmail') }), emailForm);

    // 导出账号数据（第二期）
    const exportPassword = textInput('exportPassword', 'password', 'current-password', '');
    const exportCode = state.me.totpEnabled ? textInput('exportCode', 'text', 'one-time-code', '') : null;
    const exportError = h('div', { class: 'form-error notice error', hidden: true });
    const exportSuccess = h('div', { class: 'form-error notice ok', hidden: true });
    const exportSubmit = h('button', { class: 'btn small', type: 'submit', text: t('exportButton') });
    const exportForm = h('form', { novalidate: true },
      field(t('currentPassword'), exportPassword, t('exportHint')),
      exportCode ? field(t('totpOrRecovery'), exportCode) : null,
      exportError,
      exportSuccess,
      h('div', { class: 'actions end' }, exportSubmit),
    );
    exportForm.addEventListener('submit', async (event) => {
      event.preventDefault();
      clearError(exportError);
      exportSuccess.hidden = true;
      const doExport = async (confirmationId) => {
        const res = await fetch('/api/account/export', {
          method: 'POST',
          credentials: 'same-origin',
          headers: { Accept: 'application/json', 'Content-Type': 'application/json' },
          body: JSON.stringify({
            password: exportPassword.value,
            code: exportCode ? exportCode.value : undefined,
            ...(confirmationId ? { confirmationId } : {}),
          }),
        });
        if (!res.ok) {
          let data = null;
          try {
            data = await res.json();
          } catch (_) {
            data = null;
          }
          const err = new Error((data && data.message) || 'HTTP ' + res.status);
          err.status = res.status;
          err.code = data && data.error;
          err.data = data || {};
          throw err;
        }
        const blob = await res.blob();
        const disposition = res.headers.get('Content-Disposition') || '';
        const match = /filename="([^"]+)"/.exec(disposition);
        return { blob, filename: match ? match[1] : 'fnthink-account-export.json' };
      };
      setBusy(exportSubmit, true, t('exportButton'), t('exporting'));
      try {
        const { blob, filename } = await runWithTrustedConfirmation(doExport, exportError);
        const url = URL.createObjectURL(blob);
        const anchor = document.createElement('a');
        anchor.href = url;
        anchor.download = filename;
        document.body.appendChild(anchor);
        anchor.click();
        anchor.remove();
        setTimeout(() => URL.revokeObjectURL(url), 1000);
        exportPassword.value = '';
        if (exportCode) exportCode.value = '';
        exportSuccess.textContent = t('exportDone');
        exportSuccess.hidden = false;
      } catch (err) {
        if (handleAuthFailure(err)) return;
        if (err && err.handled) return;
        showError(exportError, err);
      } finally {
        if (exportSubmit.isConnected) setBusy(exportSubmit, false, t('exportButton'), t('exporting'));
      }
    });
    const exportBlock = h('div', { class: 'sub-block security-cell' }, h('h3', { text: t('exportData') }), exportForm);

    // 注销账号（第二期）
    const deletePassword = textInput('deletePassword', 'password', 'current-password', '');
    const deleteCode = state.me.totpEnabled ? textInput('deleteCode', 'text', 'one-time-code', '') : null;
    const deleteConfirm = textInput('deleteConfirm', 'text', 'off', t('deleteConfirmPlaceholder'));
    const deleteError = h('div', { class: 'form-error notice error', hidden: true });
    const deleteSubmit = h('button', { class: 'btn small danger', type: 'submit', text: t('deleteButton') });
    const deleteForm = h('form', { novalidate: true },
      field(t('currentPassword'), deletePassword),
      deleteCode ? field(t('totpOrRecovery'), deleteCode) : null,
      field(t('deleteConfirmLabel'), deleteConfirm),
      deleteError,
      h('div', { class: 'actions' }, deleteSubmit),
    );
    deleteForm.addEventListener('submit', async (event) => {
      event.preventDefault();
      clearError(deleteError);
      if (!window.confirm(t('deleteDialog'))) return;
      setBusy(deleteSubmit, true, t('deleteButton'), t('deleting'));
      try {
        await runWithTrustedConfirmation(
          (confirmationId) => api('/delete', {
            method: 'POST',
            body: {
              password: deletePassword.value,
              code: deleteCode ? deleteCode.value : undefined,
              confirm: deleteConfirm.value,
              ...(confirmationId ? { confirmationId } : {}),
            },
          }),
          deleteError,
        );
        goLogin(t('accountDeletedDone'), 'ok');
      } catch (err) {
        if (handleAuthFailure(err)) return;
        if (err && err.handled) return;
        showError(deleteError, err);
        if (deleteSubmit.isConnected) setBusy(deleteSubmit, false, t('deleteButton'), t('deleting'));
      }
    });
    const unsafeBlock = h('div', { class: 'sub-block unsafe-zone' },
      h('h3', { text: t('deleteAccount') }),
      h('p', { class: 'section-sub unsafe-desc', text: t('deleteHint') }),
      deleteForm,
    );
    // 按内容高度配对：改密 ↔ 换邮箱（表单组），二步验证 ↔ 导出数据（轻量组），注销通栏垫底。
    securityGrid.append(pwBlock, emailBlock, totpBlock, exportBlock, unsafeBlock);

    root.append(security);

    // 设备
    const devicesCard = h('section', { class: 'card' },
      h('h2', { class: 'section-title', text: t('devices') }),
      h('p', { class: 'section-sub', text: t('devicesSub') }),
    );
    const noticeRef = h('div', { class: 'notice error', hidden: true });
    devicesCard.append(noticeRef);
    if (!state.devices.length) {
      devicesCard.append(h('div', { class: 'empty' },
        h('strong', { text: t('noDevices') }),
        t('noDevicesHint'),
      ));
    } else {
      const list = h('div', { class: 'device-list' });
      for (const device of state.devices) list.append(buildDeviceItem(device, noticeRef));
      devicesCard.append(list);
    }
    root.append(devicesCard);
    root.append(buildArchiveCard());
    root.append(buildQuickRequestsCard());
    app.append(root);
    scheduleRequestsRefresh();
  }

  function renderFatal() {
    const card = h('section', { class: 'card narrow center' });
    card.append(
      h('h1', { class: 'page-title', text: t('loadFailed') }),
      h('p', { class: 'page-sub', text: errorText(state.fatalError) }),
      h('button', { class: 'btn primary', type: 'button', text: t('retry'), on: { click: () => location.reload() } }),
    );
    app.append(card);
  }

  function render() {
    if (requestsTimer) {
      clearTimeout(requestsTimer);
      requestsTimer = null;
    }
    stopArchiveTicker();
    renderStatic();
    state.captchaToken = null;
    state.captchaReset = null;
    app.textContent = '';
    if (state.view === 'login') renderLogin();
    else if (state.view === 'register') renderRegister();
    else if (state.view === 'verifyPending') renderVerifyPending();
    else if (state.view === 'verifying') renderVerifying();
    else if (state.view === 'twofa') renderTwoFactor();
    else if (state.view === 'forgot') renderForgot();
    else if (state.view === 'reset') renderReset();
    else if (state.view === 'changeEmailConfirm') renderChangeEmailConfirm();
    else if (state.view === 'dashboard' && state.me) renderDashboard();
    else if (state.view === 'fatal') renderFatal();
    else {
      app.append(h('section', { class: 'card narrow center' }, h('p', { class: 'page-sub', text: t('loading') })));
    }
  }

  langToggle.addEventListener('click', () => {
    state.lang = state.lang === 'zh' ? 'en' : 'zh';
    localStorage.setItem('lang', state.lang);
    render();
  });

  // ================= 启动 =================
  async function init() {
    renderStatic();
    const params = new URLSearchParams(location.search);
    const verifyToken = params.get('verify');
    const resetToken = params.get('reset');
    const changeEmailToken = params.get('change_email');
    if (verifyToken || resetToken || changeEmailToken) {
      try {
        history.replaceState(null, '', location.pathname);
      } catch (_) {
        /* 忽略 history 不可用 */
      }
    }
    state.verifyToken = verifyToken;
    state.resetToken = resetToken;
    state.changeEmailToken = changeEmailToken;

    try {
      state.config = await api('/config');
    } catch (err) {
      state.view = 'fatal';
      state.fatalError = err;
      render();
      return;
    }
    if (verifyToken) {
      await handleVerifyToken(verifyToken);
      return;
    }
    if (resetToken) {
      state.view = 'reset';
      render();
      return;
    }
    if (changeEmailToken) {
      state.view = 'changeEmailConfirm';
      render();
      return;
    }
    try {
      const data = await api('/me');
      state.me = data.account;
      await loadDevices();
      await Promise.all([loadArchiveStatus(), loadRequests()]);
      state.view = 'dashboard';
      render();
    } catch (err) {
      if (err && err.status === 401) {
        state.view = 'login';
        render();
      } else {
        state.view = 'fatal';
        state.fatalError = err;
        render();
      }
    }
  }

  init();
})();