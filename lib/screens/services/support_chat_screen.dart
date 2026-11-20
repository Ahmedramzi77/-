import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../services/auth_service.dart';
import '../../services/db.dart';
import '../../widgets/common.dart';

/// شاشة شآت آب - الدعم الفني (مطابقة للقطة الشاشة 15)
class SupportChatScreen extends StatefulWidget {
  final String? threadUid;
  final String? threadName;
  final bool asAdmin;
  const SupportChatScreen({
    super.key,
    this.threadUid,
    this.threadName,
    this.asAdmin = false,
  });

  @override
  State<SupportChatScreen> createState() => _SupportChatScreenState();
}

class _SupportChatScreenState extends State<SupportChatScreen> {
  final _msgCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final auth = context.read<AuthService>();
      final uid = widget.threadUid ?? auth.user?.id;
      if (uid != null) {
        Db.instance.markChatRead(uid, admin: widget.asAdmin);
      }
    });
  }

  Future<void> _send() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty) return;
    final auth = context.read<AuthService>();
    final u = auth.user!;
    final threadUid = widget.threadUid ?? u.id;
    final threadName = widget.threadName ?? u.name;
    _msgCtrl.clear();
    await Db.instance.sendChat(
      threadUid: threadUid,
      threadName: threadName,
      text: text,
      fromAdmin: widget.asAdmin,
      senderName: widget.asAdmin ? 'الإدارة (${u.name})' : u.name,
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final u = auth.user!;
    final threadUid = widget.threadUid ?? u.id;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.asAdmin
            ? 'محادثة: ${widget.threadName ?? ''}'
            : 'شآت آب'),
        actions: [
          if (!widget.asAdmin && auth.settings.whatsapp.isNotEmpty)
            IconButton(
              tooltip: 'تواصل واتساب',
              icon: const Icon(Icons.chat),
              onPressed: () => openWhatsApp(
                context,
                phone: auth.settings.whatsapp,
                message: 'السلام عليكم، معكم ${u.name} (حساب #${u.accountNumber})',
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          if (!widget.asAdmin)
            _ManagersContactStrip(settings: auth.settings, user: u),
          Expanded(
            child: StreamView<List<ChatMessage>>(
              stream: Db.instance.chatMessages(threadUid),
              builder: (context, msgs) {
                if (msgs.isEmpty) {
                  return const EmptyView(
                    icon: Icons.chat_bubble_outline,
                    text: 'اكتب رسالتك للدعم الفني وسيتم الرد عليك فوراً',
                  );
                }
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(14),
                  itemCount: msgs.length,
                  itemBuilder: (c, i) {
                    final m = msgs[i];
                    final mine =
                        widget.asAdmin ? m.fromAdmin : !m.fromAdmin;
                    return Align(
                      alignment:
                          mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        constraints: const BoxConstraints(maxWidth: 300),
                        decoration: BoxDecoration(
                          color: mine ? AppColors.primary : Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                                color: Colors.black.withValues(alpha: .05),
                                blurRadius: 4),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              m.text,
                              style: TextStyle(
                                color: mine ? Colors.white : AppColors.text,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              fmtDate(m.createdAt),
                              style: TextStyle(
                                color:
                                    mine ? Colors.white70 : AppColors.muted,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          // شريط كتابة الرسالة (مطابق للقطة الشاشة 15)
          SafeArea(
            top: false,
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: const Color(0xFFDADCE0)),
                      ),
                      child: TextField(
                        controller: _msgCtrl,
                        onSubmitted: (_) => _send(),
                        decoration: const InputDecoration(
                          hintText: 'نص الرسالة',
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          fillColor: Colors.transparent,
                          prefixIcon: Icon(Icons.check, size: 20),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(Icons.image, color: AppColors.primary, size: 28),
                  const SizedBox(width: 8),
                  const Icon(Icons.camera_alt,
                      color: AppColors.primary, size: 28),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: _send,
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child:
                          const Icon(Icons.arrow_forward, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ManagersContactStrip extends StatelessWidget {
  final AppSettings settings;
  final AppUser user;
  const _ManagersContactStrip({
    required this.settings,
    required this.user,
  });

  @override
  Widget build(BuildContext context) {
    final items = [
      (
        role: 'المدير العام',
        name: settings.managerName,
        phone: settings.managerPhone,
        icon: Icons.admin_panel_settings,
        color: AppColors.primaryDark,
      ),
      (
        role: 'مسؤول الشحن والتغذية',
        name: settings.rechargeManagerName,
        phone: settings.rechargeWhatsapp,
        icon: Icons.bolt,
        color: AppColors.success,
      ),
      (
        role: 'مسؤول الواتس والتوثيق',
        name: settings.whatsappManagerName,
        phone: settings.whatsapp,
        icon: Icons.chat,
        color: const Color(0xFF25D366),
      ),
      (
        role: 'مسؤول الدعم الفني',
        name: settings.supportManagerName,
        phone: settings.supportPhone,
        icon: Icons.support_agent,
        color: const Color(0xFF00ACC1),
      ),
    ];

    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.contact_support,
                  size: 16, color: AppColors.primaryDark),
              SizedBox(width: 6),
              Text(
                'التواصل المباشر مع مسؤولي الأقسام',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 13,
                  color: AppColors.primaryDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 112,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final it = items[i];
                final msg =
                    'السلام عليكم (${it.role})، معكم ${user.name} (حساب #${user.accountNumber})';
                return Container(
                  width: 196,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: it.color.withValues(alpha: .06),
                    borderRadius: BorderRadius.circular(16),
                    border:
                        Border.all(color: it.color.withValues(alpha: .26)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 15,
                            backgroundColor: it.color.withValues(alpha: .16),
                            child: Icon(it.icon, size: 16, color: it.color),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  it.role,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 12,
                                    color: it.color,
                                  ),
                                ),
                                Text(
                                  it.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.muted,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 32,
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6),
                                  backgroundColor: const Color(0xFF25D366),
                                ),
                                onPressed: () => openWhatsApp(context,
                                    phone: it.phone, message: msg),
                                icon: const Icon(Icons.chat, size: 14),
                                label: const Text('واتساب',
                                    style: TextStyle(fontSize: 11)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          SizedBox(
                            width: 36,
                            height: 32,
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                padding: EdgeInsets.zero,
                              ),
                              onPressed: () => callPhone(context, it.phone),
                              child: Icon(Icons.call,
                                  size: 16, color: it.color),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
