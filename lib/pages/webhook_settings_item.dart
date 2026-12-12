part of 'webhook_settings_page.dart';

// R3 拆分：通道卡片构建巨型方法迁出（extension 共享 State 私有成员）
// ignore_for_file: invalid_use_of_protected_member

extension _WebhookFormMethods on _WebhookSettingsPageState {
  /// 本条通道的编辑卡（T07-B 起是**单通道**详情页的唯一一张卡）。
  ///
  /// ⚠ 与平铺页时代最大的差别：这里没有 `index`。以前一行对应九条并行列表的同一个
  /// 下标，删一行要九处同步收缩，漏一处就"行串台"；现在字段都是本页的标量，
  /// 结构上不可能错位。
  Widget _buildChannelCard(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final visual = _typeVisual(_effectiveSlug);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardBg(context),
        boxShadow: appCardShadows(context),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(visual.icon, size: 18, color: visual.color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _channelTypeLabel(context, _effectiveSlug),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryLabel(context),
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                // 健康徽标：形状在共用的 ChannelHealthBadge 里，三态判定在
                // channelHealthState 里 —— 都只有一个来源（T04）。
                ChannelHealthBadge(health: _healthInfo),
              ],
            ),
            const SizedBox(height: 12),
            _buildFieldLabel(context, l10n.channelName),
            TextField(
              key: const ValueKey('webhook-name-field'),
              contextMenuBuilder: AppTextSelectionMenu.editableText,
              controller: _nameController,
              decoration: _inputDecoration(
                context,
                hint: l10n.webhookChannelNameHint,
              ),
              style: TextStyle(
                fontSize: 14,
                color: AppColors.primaryLabel(context),
              ),
              onChanged: (_) {
                // 标题跟着名字走：不重绘就还是"新增 Webhook 通道"
                setState(() {});
              },
            ),
            const SizedBox(height: 12),
            _buildFieldLabel(context, l10n.webhookUrlLabel),
            TextField(
              contextMenuBuilder: AppTextSelectionMenu.editableText,
              controller: _urlController,
              decoration: _inputDecoration(
                context,
                hint: l10n.webhookUrlPlaceholder,
                dense: false,
              ),
              style: TextStyle(
                fontSize: 15,
                color: AppColors.primaryLabel(context),
              ),
              maxLines: 1,
              onChanged: (_) {
                // 「自动识别」的类型、能力位（要不要密钥框、能不能选格式）都随 URL 变
                setState(() {});
              },
            ),
            // R9-B：地址是明文 HTTP 时说真话 —— 存得进去（不丢已有配置），但系统会拒绝
            // 明文，推送与探测一条都发不出去。形状与下面飞书那条降级提示是同一枚。
            if (_isCleartextUrl) ...[
              const SizedBox(height: 6),
              _buildCleartextWarning(context),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Text(
                  l10n.channelTypeLabel,
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.secondaryLabel(context),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: _buildChannelTypeSelector(context)),
                // T227：换过幻念服务器后老通道不会自动跟着变 —— 这里给一次显式重判。
                IconButton(
                  key: const ValueKey('webhook-redetect-type'),
                  tooltip: l10n.channelTypeRedetect,
                  onPressed: () => _redetectChannelType(context),
                  icon: const Icon(Icons.autorenew, size: 18),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                ),
              ],
            ),
            if (_supportsSigning) ...[
              const SizedBox(height: 12),
              _buildFieldLabel(context, l10n.webhookSecretLabel),
              TextField(
                contextMenuBuilder: AppTextSelectionMenu.editableText,
                controller: _secretController,
                obscureText: !_secretVisible,
                decoration: _inputDecoration(
                  context,
                  hint: channelSigningHintFor(l10n, visual),
                  dense: false,
                  suffix: IconButton(
                    icon: Icon(
                      _secretVisible
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 18,
                      color: AppColors.tertiaryLabel(context),
                    ),
                    onPressed: _toggleSecretVisible,
                    constraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 36,
                    ),
                    padding: EdgeInsets.zero,
                  ),
                ),
                style: TextStyle(
                  fontSize: 15,
                  color: AppColors.primaryLabel(context),
                ),
                maxLines: 1,
              ),
            ],
            // T188 片1：请求方法档位。⚠ 档位文字**不进 ARB**：GET/POST/PUT/PATCH/DELETE 是
            // HTTP 协议动词，翻成中文就对不上日志与对端文档；只有字段标签需要翻译。
            if (_supportsCustomHttpMethod) ...[
              const SizedBox(height: 12),
              _buildFieldLabel(context, l10n.webhookHttpMethodLabel),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _httpMethodOptions.map((method) {
                  final selected = _httpMethod == method;
                  return GestureDetector(
                    key: ValueKey('webhook-http-method-$method'),
                    onTap: () {
                      setState(() {
                        _httpMethod = method;
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? AppColors.blue.withValues(alpha: 0.12)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: selected
                              ? AppColors.blue
                              : AppColors.separator(context),
                        ),
                      ),
                      child: Text(
                        method,
                        style: TextStyle(
                          fontSize: 12,
                          color: selected
                              ? AppColors.blue
                              : AppColors.secondaryLabel(context),
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.normal,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
            // T188 片1 第②刀：自定义请求头。形状是"每行 `名称: 值`"的纯文本 ——
            // 让用户在一个 TextField 里粘贴一段头，比做九行键值对编辑器省事；
            // 解析（首个冒号切分、同名后者胜、空行丢弃）只在 codec 一处，保存与测试共用。
            if (_supportsCustomHeaders) ...[
              const SizedBox(height: 12),
              _buildFieldLabel(context, l10n.webhookHeadersLabel),
              TextField(
                key: const ValueKey('webhook-headers'),
                contextMenuBuilder: AppTextSelectionMenu.editableText,
                controller: _headersController,
                decoration: _inputDecoration(
                  context,
                  hint: l10n.webhookHeadersHint,
                  dense: false,
                ),
                style: TextStyle(
                  fontSize: 14,
                  color: AppColors.primaryLabel(context),
                ),
                maxLines: 3,
                minLines: 1,
              ),
            ],
            // 该通道的实发正文不吃自定义格式/模板（能力位 customTemplate=false）时，
            // 连整排选择器一起收掉：以前给了入口也毫无作用，用户以为设置了其实没有。
            if (_supportsCustomTemplate) ...[
              const SizedBox(height: 12),
              // 消息格式选择器：default / text / markdown / json / xml
              Row(
                children: [
                  Text(
                    l10n.webhookFormatLabel,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.secondaryLabel(context),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: _formatOptions.map((fmt) {
                          final selected = _messageFormat == fmt;
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: GestureDetector(
                              onTap: () {
                                setState(() {
                                  _messageFormat = fmt;
                                });
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? AppColors.blue.withValues(alpha: 0.12)
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: selected
                                        ? AppColors.blue
                                        : AppColors.separator(context),
                                  ),
                                ),
                                child: Text(
                                  _messageFormatLabel(context, fmt),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: selected
                                        ? AppColors.blue
                                        : AppColors.secondaryLabel(context),
                                    fontWeight: selected
                                        ? FontWeight.w600
                                        : FontWeight.normal,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ],
              ),
              // 飞书 markdown 降级提示
              if (_messageFormat == 'markdown' &&
                  (_urlController.text.toLowerCase().contains('feishu') ||
                      _urlController.text.toLowerCase().contains(
                        'larksuite',
                      ))) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.orange.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppColors.orange.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        size: 14,
                        color: AppColors.orange,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          l10n.feishuMarkdownDowngradeHint,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.orange,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              // 模板编辑器：仅当 format != default 时显示
              if (_messageFormat != 'default') ...[
                const SizedBox(height: 10),
                Text(
                  l10n.webhookTemplateLabel,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.secondaryLabel(context),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${l10n.webhookTemplateHint} ${templateVarTokens(webhookTemplateVars)}',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.tertiaryLabel(context),
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: commonTemplateVars(webhookTemplateVars).map((v) {
                    return ActionChip(
                      label: Text(
                        '%${v.token}%',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.blue,
                        ),
                      ),
                      backgroundColor: AppColors.blue.withValues(alpha: 0.08),
                      side: BorderSide.none,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _insertTemplateVar('%${v.token}%'),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 6),
                TextField(
                  contextMenuBuilder: AppTextSelectionMenu.editableText,
                  controller: _templateController,
                  minLines: 3,
                  maxLines: 8,
                  decoration: _inputDecoration(
                    context,
                    hint: _templateHintFor(_messageFormat),
                    mono: true,
                  ),
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.primaryLabel(context),
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ],
            const SizedBox(height: 12),
            _buildWebhookTypeHint(_urlController.text, context),
            if (_testResult != null) ...[
              const SizedBox(height: 10),
              _buildTestResultBox(context),
            ],
          ],
        ),
      ),
    );
  }

  /// 把模板变量插到光标处（没有光标就追加到末尾）。
  void _insertTemplateVar(String v) {
    final sel = _templateController.selection;
    final text = _templateController.text;
    final newText = sel.start >= 0
        ? text.replaceRange(sel.start, sel.end >= 0 ? sel.end : sel.start, v)
        : text + v;
    _templateController.text = newText;
    _templateController.selection = TextSelection.collapsed(
      offset: (sel.start >= 0 ? sel.start : text.length) + v.length,
    );
    setState(() {});
  }

  /// 示例正文（只是输入框的占位提示，不参与出站载荷）。
  String _templateHintFor(String fmt) {
    if (fmt == 'json') {
      return '{"title":"%title%","content":"%content%"}';
    }
    if (fmt == 'xml') {
      return '<notification><title>%title%</title></notification>';
    }
    return '## %title%\n%content%';
  }

  Widget _buildFieldLabel(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          color: AppColors.secondaryLabel(context),
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  /// 当前地址是不是**明文** HTTP（R9-B）。
  ///
  /// 判据只看 scheme：`ChannelUrlPolicy` 认的是「绝对 URL + http/https 两种 scheme」，
  /// 而系统这一侧只放行 https（`network_security_config.xml` 的
  /// `cleartextTrafficPermitted="false"`，OkHttp 从 API 24 起就按它拒）。两边的差集就是
  /// "配得进、发不出"的那一格 —— 保存页必须把这句话说出来，不能静默通过。
  ///
  /// 这句断言的**真值来源**由 `cleartext_warning_truth_test` 钉住：配置哪天为了自建
  /// ntfy / Gotify 放开了明文（挂账 B10），这条守卫会红，迫使警告跟着改或删。
  bool get _isCleartextUrl =>
      _urlController.text.trim().toLowerCase().startsWith('http://');

  /// 明文 HTTP 警示条（与飞书 markdown 降级提示同一枚形状：橙色底 + 警示图标）。
  Widget _buildCleartextWarning(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      key: const ValueKey('webhook-cleartext-warning'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.orange.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.orange.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            size: 14,
            color: AppColors.orange,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              l10n.webhookCleartextWarning,
              style: const TextStyle(fontSize: 11, color: AppColors.orange),
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _inputDecoration(
    BuildContext context, {
    required String hint,
    bool dense = true,
    bool mono = false,
    Widget? suffix,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(
        fontSize: mono ? 12 : 13,
        color: AppColors.tertiaryLabel(context),
        fontFamily: mono ? 'monospace' : null,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: AppColors.separator(context)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: AppColors.separator(context)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.blue),
      ),
      contentPadding: EdgeInsets.symmetric(
        horizontal: 12,
        vertical: dense ? 10 : 12,
      ),
      isDense: true,
      filled: true,
      fillColor: AppColors.inputBg(context),
      suffixIcon: suffix,
    );
  }

  /// 测试结论框（成功绿 / 失败红，附「已签名」标）。
  /// 以前它按 `_testIndex == index` 决定画在哪张卡上 —— 单通道形态下没有这件事。
  Widget _buildTestResultBox(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ok = _testSuccess ?? false;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: (ok ? AppColors.green : AppColors.red).withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            ok ? Icons.check_circle : Icons.error,
            color: ok ? AppColors.green : AppColors.red,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _testResult!,
                  style: TextStyle(
                    fontSize: 12,
                    color: ok ? AppColors.green : AppColors.red,
                  ),
                ),
                if (_testSigned == true) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.blue.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.verified_user_outlined,
                          size: 11,
                          color: AppColors.blue,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          l10n.webhookSigned,
                          style: const TextStyle(
                            fontSize: 10,
                            color: AppColors.blue,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 档位 → 显示名。**档位名单本身来自原生**（`_formatOptions`），这里只负责渲染：
  /// default/text 有译文，markdown/json/xml 是品牌名不翻译，
  /// 名单里出现 Dart 没登记的新档位就原样显示 token（与未知通道 slug 同一口径 ——
  /// 宁可显示原文也不许把选项藏掉，那样用户会以为功能被删了）。
  String _messageFormatLabel(BuildContext context, String fmt) {
    final l10n = AppLocalizations.of(context);
    switch (fmt) {
      case 'default':
        return l10n.msgFormatDefault;
      case 'text':
        return l10n.msgFormatText;
      case 'markdown':
        return 'Markdown';
      case 'json':
        return 'JSON';
      case 'xml':
        return 'XML';
      default:
        return fmt;
    }
  }

  /// 渠道类型选择器：iOS 风格输入框样式 + 弹窗选择（替代 Material DropdownButton）
  Widget _buildChannelTypeSelector(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isAuto = _channelType.isEmpty || _channelType == 'auto';
    final detectedSlug = WebhookChannel.detectTypeFromUrl(
      _urlController.text,
      extraHosts: _fnthinkHosts,
    ).value;
    final display = isAuto
        ? (detectedSlug == 'generic'
              ? l10n.channelTypeAuto
              : l10n.channelTypeAutoWith(
                  _channelTypeLabel(context, detectedSlug),
                ))
        : _channelTypeLabel(context, _channelType);
    final visual = _typeVisual(isAuto ? detectedSlug : _channelType);

    return InkWell(
      onTap: () => _showChannelTypePicker(context),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.inputBg(context),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.separator(context)),
        ),
        child: Row(
          children: [
            Icon(visual.icon, size: 16, color: visual.color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                display,
                style: TextStyle(
                  fontSize: 14,
                  color: AppColors.primaryLabel(context),
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(
              Icons.chevron_right,
              size: 18,
              color: AppColors.tertiaryLabel(context),
            ),
          ],
        ),
      ),
    );
  }

  /// 类型下拉的候选项：**描述符列表**（原生表为准）。
  /// 描述符没拉到时退回 Dart 枚举，保证离线也能改类型。
  List<String> _typeSlugs() {
    final descriptors = _descriptors.webhook;
    if (descriptors.isNotEmpty) {
      return descriptors.map((d) => d.key).toList(growable: false);
    }
    return WebhookChannelType.values
        .map((t) => t.value)
        .toList(growable: false);
  }

  /// 渠道类型选择弹窗（与主题/语言选择同款 iOS 风格）
  ///
  /// T90 片23：这一枚收进**现成的** `showIosOptionPicker` —— 形状一模一样
  /// （标题 + 若干行 + 行首图标 + 选中打勾 + 选中回一个值），与片6 迁过的主题/语言
  /// 那一族是同一件。`IosPickerOption` 的 `icon` / `iconColor` 两个口正好对上旧的
  /// `_buildTypeOption` 那一枚彩色圆底图标。
  ///
  /// ⚠ **那一处圆底要跟着搬**（旧形状：36×36、圆角 8、底色是该类型色 15% 透明）。
  /// `IosPickerOption` 画的是**裸图标**，不画那个底 ⇒ 换件后图标会"浮"在文字旁边，
  /// 与主题/语言那两枚一致，但**与这一屏换件前不一致**。这是形状取舍，由维护者拍板
  /// （要么就这样，要么给 `IosPickerOption` 补一个带底色的口）；先按现状换，不自己改样式。
  Future<void> _showChannelTypePicker(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final detectedSlug = WebhookChannel.detectTypeFromUrl(
      _urlController.text,
      extraHosts: _fnthinkHosts,
    ).value;

    final picked = await showIosOptionPicker<String>(
      context,
      title: l10n.selectChannelType,
      // ⚠ 「自动」那一档**永远**是 `selected` 的候选之一（空字符串也映射到它），
      //   而 `showIosOptionPicker` 只在 `value == selectedValue` 时打勾 ⇒
      //   把当前值规范化成 'auto' 再传，否则空值那一档不打勾（用户看不出自己选的是哪一档）。
      selectedValue: _channelType.isEmpty ? 'auto' : _channelType,
      options: [
        IosPickerOption<String>(
          value: 'auto',
          icon: Icons.auto_awesome,
          iconColor: AppColors.blue,
          label: detectedSlug == 'generic'
              ? l10n.channelTypeAuto
              : l10n.channelTypeAutoWith(
                  _channelTypeLabel(context, detectedSlug),
                ),
        ),
        ..._typeSlugs().map((slug) {
          final visual = _typeVisual(slug);
          return IosPickerOption<String>(
            value: slug,
            icon: visual.icon,
            iconColor: visual.color,
            label: _channelTypeLabel(context, slug),
          );
        }),
      ],
    );
    // 被点外面关掉（null）= 什么都不改，与旧 `showDialog` 行为一致。
    if (picked == null) return;
    // ⚠ **这里必须是 `'auto'` 本身，不是空字符串**：旧形状按「自动」那一档时
    //   `setState(() => _channelType = 'auto')` —— 存的是字面量 `'auto'`。
    //   页面读它时把 `''` 与 `'auto'` 都当「自动」（`isAuto`），所以两者显示一样，
    //   但**存下去的字面量不同** ⇒ 顺手"规范化"成 `''` 会改掉写进 DB 的值
    //   （备份/迁移/原生同步都以那个字面量为准）。写用例时才发现这一条。
    setState(() => _channelType = picked);
  }

  /// URL 识别提示区。
  /// 尊重手动指定的通道类型（自建 ntfy/Gotify 服务器 host 不可枚举，
  /// 纯 URL 探测会把手动选择的类型误显示为「通用 Webhook」，误导用户）；
  /// 仅当处于「自动识别」模式时才按 URL host 探测。
  Widget _buildWebhookTypeHint(String urlStr, BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final url = urlStr.trim();
    if (url.isEmpty) {
      // 未填 URL：没有类型可识别，用中性样式（不冒充某个平台的名字和颜色）
      return _typeHintChip(
        context,
        name: l10n.urlEmpty,
        desc: l10n.urlPlaceholder,
        icon: Icons.link_off,
        color: AppColors.secondaryLabel(context),
      );
    }
    final visual = _typeVisual(_effectiveSlug);
    return _typeHintChip(
      context,
      name: channelHintNameFor(l10n, visual),
      desc: channelDescFor(l10n, visual),
      icon: visual.icon,
      color: visual.color,
    );
  }

  /// 「URL 识别」提示卡片：图标 + 平台名 + 一句说明。
  Widget _typeHintChip(
    BuildContext context, {
    required String name,
    required String desc,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: color,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  desc,
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.secondaryLabel(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
