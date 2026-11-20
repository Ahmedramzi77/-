import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/pricing.dart';
import '../core/theme.dart';
import '../core/utils.dart';
import '../models/models.dart';
import '../services/db.dart';

/// نتيجة نافذة تأكيد الطلب
enum OrderAction { ok, sms, whatsapp }

/// نافذة "تأكيد الطلب" المطابقة للتطبيق المرجعي:
/// تفاصيل الطلب (الخدمة | الصنف | رقم الهاتف) + تفاصيل التكلفة (المبلغ | النسبة | التكلفة)
/// + الإجمالي بالكلمات + آخر عملية لهذا الرقم + لوحة أرقام "المبلغ المستلم" + 3 أزرار.
Future<OrderAction?> showOrderConfirm(
  BuildContext context, {
  required String service,
  required String item,
  required String phone,
  required double baseAmount,
  required double ratePercent,
  required double total,
  String currencyLabel = 'ريال',
  String? gatewayLabel,
  double? conversionRate,
  Color color = AppColors.primary,
  int quantity = 1,
}) {
  return showDialog<OrderAction>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _OrderConfirmDialog(
      service: service,
      item: item,
      phone: phone,
      baseAmount: baseAmount,
      ratePercent: ratePercent,
      total: total,
      currencyLabel: currencyLabel,
      gatewayLabel: gatewayLabel,
      conversionRate: conversionRate,
      color: color,
      quantity: quantity,
    ),
  );
}

class _OrderConfirmDialog extends StatefulWidget {
  final String service;
  final String item;
  final String phone;
  final double baseAmount;
  final double ratePercent;
  final double total;
  final String currencyLabel;
  final String? gatewayLabel;
  final double? conversionRate;
  final Color color;
  final int quantity;
  const _OrderConfirmDialog({
    required this.service,
    required this.item,
    required this.phone,
    required this.baseAmount,
    required this.ratePercent,
    required this.total,
    required this.currencyLabel,
    this.gatewayLabel,
    this.conversionRate,
    required this.color,
    required this.quantity,
  });

  @override
  State<_OrderConfirmDialog> createState() => _OrderConfirmDialogState();
}

class _OrderConfirmDialogState extends State<_OrderConfirmDialog> {
  String _received = '';
  bool _hideLast = false;
  late final Future<Txn?> _lastFuture =
      Db.instance.lastTxnForTarget(widget.phone);

  void _tap(String k) {
    setState(() {
      if (k == 'x') {
        if (_received.isNotEmpty) {
          _received = _received.substring(0, _received.length - 1);
        }
      } else if (_received.length < 9) {
        _received += k;
      }
    });
  }

  Widget _table(List<String> heads, List<String> values) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF1F1F3),
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [
          BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 3))
        ],
      ),
      child: Table(
        border: const TableBorder(
          verticalInside: BorderSide(color: Color(0xFFD5D5DA)),
          horizontalInside: BorderSide(color: Color(0xFF9E9E9E), width: 1.2),
        ),
        children: [
          TableRow(children: [
            for (final h in heads)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(h,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: Color(0xFFB0284A),
                        fontWeight: FontWeight.w900,
                        fontSize: 15)),
              ),
          ]),
          TableRow(children: [
            for (final v in values)
              Padding(
                padding:
                    const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
                child: Text(v,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: Color(0xFF546E7A),
                        fontWeight: FontWeight.w800,
                        fontSize: 15)),
              ),
          ]),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rec = parseNum(_received);
    final change = rec - widget.total;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Spacer(),
                InkWell(
                  onTap: () => Navigator.pop(context),
                  borderRadius: BorderRadius.circular(30),
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFFFFEBEE),
                      border: Border.all(color: const Color(0xFFEF9A9A)),
                    ),
                    child: const Icon(Icons.close, color: Colors.red),
                  ),
                ),
              ],
            ),
            const Center(
              child: CircleAvatar(
                radius: 40,
                backgroundColor: Colors.white,
                child: Icon(Icons.info_outline,
                    color: Color(0xFFFFA000), size: 74),
              ),
            ),
            const SizedBox(height: 6),
            const Row(
              children: [
                Expanded(child: Divider(color: Color(0xFFFFA000))),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Text('تأكيد الطلب',
                      style: TextStyle(
                          color: Color(0xFFFFA000),
                          fontSize: 22,
                          fontWeight: FontWeight.w900)),
                ),
                Expanded(child: Divider(color: Color(0xFFFFA000))),
              ],
            ),
            const SizedBox(height: 10),
            const Text('تفاصيل الطلب',
                style: TextStyle(
                    color: Color(0xFF1565C0),
                    fontWeight: FontWeight.w900,
                    fontSize: 16)),
            const SizedBox(height: 6),
            _table(['الخدمة', 'الصنف', 'رقم الهاتف'],
                [widget.service, widget.item, widget.phone]),
            const SizedBox(height: 14),
            const Text('تفاصيل التكلفة',
                style: TextStyle(
                    color: Color(0xFF1565C0),
                    fontWeight: FontWeight.w900,
                    fontSize: 16)),
            const SizedBox(height: 6),
            _table([
              'المبلغ الأساسي',
              'معامل التحويل',
              widget.quantity > 1 ? 'الإجمالي × ${widget.quantity}' : 'التكلفة'
            ], [
              money(widget.baseAmount),
              widget.ratePercent > 0
                  ? '× ${widget.ratePercent.toStringAsFixed(2)}'
                  : '× 1.00 (مباشر)',
              money(widget.total),
            ]),
            if (widget.gatewayLabel != null && widget.gatewayLabel!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: const Color(0xFFE3F2FD),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF90CAF9)),
                ),
                child: Text(
                  'البوابة: ${widget.gatewayLabel}'
                  '${(widget.conversionRate ?? 1) > 1 ? ' • 1 قديم = ${widget.conversionRate!.toStringAsFixed(2)} جديد' : ''}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: Color(0xFF0D47A1),
                      fontWeight: FontWeight.w800,
                      fontSize: 12),
                ),
              ),
            ],
            const SizedBox(height: 10),
            Text(
              '*اجمالي التكلفة : ${arabicNumberWords(widget.total)} ${widget.currencyLabel}',
              textAlign: TextAlign.center,
              style:
                  const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
            ),
            const SizedBox(height: 10),
            if (!_hideLast)
              FutureBuilder<Txn?>(
                future: _lastFuture,
                builder: (c, s) {
                  final t = s.data;
                  if (t == null) return const SizedBox.shrink();
                  return Container(
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFCFD8DC)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.notifications_active,
                                color: Colors.red),
                            const SizedBox(width: 6),
                            const Expanded(
                              child: Text('اخر عملية لهذا الرقم',
                                  style:
                                      TextStyle(fontWeight: FontWeight.w900)),
                            ),
                            Text(fmtDate(t.createdAt),
                                style: const TextStyle(
                                    fontSize: 11, color: AppColors.muted)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(t.title,
                            style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF455A64))),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: TxnStatus.color(t.status)
                                    .withValues(alpha: .12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(TxnStatus.label(t.status),
                                  style: TextStyle(
                                      color: TxnStatus.color(t.status),
                                      fontWeight: FontWeight.w900)),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE0F7FA),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text('\$ ${money(t.charged)}',
                                  style: const TextStyle(
                                      color: Color(0xFF00695C),
                                      fontWeight: FontWeight.w900)),
                            ),
                            const Spacer(),
                            TextButton(
                              onPressed: () =>
                                  setState(() => _hideLast = true),
                              child: const Text('اخفاء التنبية',
                                  style: TextStyle(
                                      decoration: TextDecoration.underline)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF5F5F7),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text('المبلغ المستلم',
                            style: TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w700)),
                      ),
                      Expanded(
                        child: Container(
                          height: 44,
                          alignment: Alignment.center,
                          color: Colors.white,
                          child: Text(
                            _received.isEmpty ? '' : money(rec),
                            style: const TextStyle(
                                fontSize: 20, fontWeight: FontWeight.w900),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_received.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        change >= 0
                            ? 'الباقي للعميل: ${money(change)}'
                            : 'المتبقي على العميل: ${money(-change)}',
                        style: TextStyle(
                            color: change >= 0
                                ? AppColors.success
                                : AppColors.danger,
                            fontWeight: FontWeight.w800),
                      ),
                    ),
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final k in [
                        '1', '2', '3', '4', '5', '6', '7', '8', '9', '0', 'x'
                      ])
                        InkWell(
                          onTap: () => _tap(k),
                          borderRadius: BorderRadius.circular(30),
                          child: Container(
                            width: 50,
                            height: 50,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(0xFFEDEDF0),
                              boxShadow: const [
                                BoxShadow(
                                    color: Colors.black12,
                                    blurRadius: 3,
                                    offset: Offset(0, 2))
                              ],
                            ),
                            child: Text(k,
                                style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w600)),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _ActionBtn(
                    label: 'موافق',
                    icon: Icons.check_circle_outline,
                    color: const Color(0xFF64C11F),
                    onTap: () => Navigator.pop(context, OrderAction.ok),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ActionBtn(
                    label: 'عبر الرسائل',
                    icon: Icons.mail_outline,
                    color: const Color(0xFF2E86DE),
                    onTap: () => Navigator.pop(context, OrderAction.sms),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ActionBtn(
                    label: 'عبر الواتس',
                    icon: Icons.chat,
                    color: const Color(0xFF2E86DE),
                    onTap: () => Navigator.pop(context, OrderAction.whatsapp),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  const _ActionBtn(
      {required this.label,
      required this.icon,
      required this.color,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
          child: FittedBox(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: Colors.white, size: 22),
                const SizedBox(width: 6),
                Text(label,
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 16)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// مشاركة إشعار العملية عبر الرسائل النصية (SMS)
Future<void> shareViaSms(BuildContext context,
    {required String phone, required String message}) async {
  final uri = Uri(
    scheme: 'sms',
    path: normalizePhone(phone),
    queryParameters: {'body': message},
  );
  try {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      showMsg(context, 'تعذر فتح تطبيق الرسائل', error: true);
    }
  } catch (_) {
    if (context.mounted) showMsg(context, 'تعذر فتح تطبيق الرسائل', error: true);
  }
}
