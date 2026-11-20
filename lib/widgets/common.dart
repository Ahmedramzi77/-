import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/utils.dart';

/// زر رجوع مربع بإطار (كما في التصميم)
class SquareBackButton extends StatelessWidget {
  final Color color;
  const SquareBackButton({super.key, this.color = AppColors.text});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => Navigator.maybePop(context),
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: .35)),
        ),
        // الأيقونة تنعكس تلقائياً في الاتجاه العربي (RTL)
        child: Icon(Icons.arrow_back_ios_new, color: color, size: 22),
      ),
    );
  }
}

/// ترويسة بيضاء بعنوان وزر رجوع وزر تحديث (للشاشات الشبكية)
class LightHeader extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final List<Widget> actions;
  final bool showBack;
  const LightHeader(
      {super.key,
      required this.title,
      this.actions = const [],
      this.showBack = true});

  @override
  Size get preferredSize => const Size.fromHeight(76);

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Container(
        color: Colors.white,
        height: 76,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            if (showBack) const SquareBackButton(),
            const SizedBox(width: 14),
            Expanded(
              child: Text(title,
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w800)),
            ),
            ...actions,
          ],
        ),
      ),
    );
  }
}

/// زر مربع بنفسجي (تحديث/فلتر)
class PurpleSquareButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  const PurpleSquareButton({super.key, required this.icon, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primary,
      borderRadius: BorderRadius.circular(16),
      elevation: 4,
      shadowColor: AppColors.primary.withValues(alpha: .4),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: SizedBox(
            width: 50, height: 50, child: Icon(icon, color: Colors.white)),
      ),
    );
  }
}

class SearchField extends StatelessWidget {
  final String hint;
  final ValueChanged<String> onChanged;
  const SearchField({super.key, this.hint = 'بحث', required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return TextField(
      onChanged: onChanged,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: const Icon(Icons.search, color: AppColors.primary),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}

/// أيقونة خدمة داخل مربع ملون مع عنوان
class ServiceTile extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final double size;
  const ServiceTile({
    super.key,
    required this.title,
    required this.icon,
    required this.color,
    required this.onTap,
    this.size = 70,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: color.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(icon, color: color, size: size * .5),
            ),
            const SizedBox(height: 8),
            Text(title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w700, height: 1.2)),
          ],
        ),
      ),
    );
  }
}

/// بطاقة شبكية (الخدمات/البرامج/الألعاب)
class GridCard extends StatelessWidget {
  final String title;
  final Color color;
  final IconData icon;
  final VoidCallback onTap;
  const GridCard(
      {super.key,
      required this.title,
      required this.color,
      required this.icon,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Column(
          children: [
            Expanded(
              child: Container(
                margin: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: LinearGradient(
                    colors: [color, color.withValues(alpha: .65)],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                ),
                child: Center(
                    child: Icon(icon, color: Colors.white, size: 40)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
              child: Text(title,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 14, height: 1.2)),
            ),
          ],
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(text,
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// عنوان بخطوط جانبية (البيانات الشخصية)
class DividerTitle extends StatelessWidget {
  final String text;
  const DividerTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          const Expanded(child: Divider(color: AppColors.primary)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(text,
                style: const TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w800,
                    fontSize: 16)),
          ),
          const Expanded(child: Divider(color: AppColors.primary)),
        ],
      ),
    );
  }
}

class AppField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final IconData? icon;
  final TextInputType? keyboard;
  final bool obscure;
  final Widget? suffix;
  final String? Function(String?)? validator;
  final int maxLines;
  final bool enabled;
  const AppField({
    super.key,
    required this.controller,
    required this.label,
    this.icon,
    this.keyboard,
    this.obscure = false,
    this.suffix,
    this.validator,
    this.maxLines = 1,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboard,
        obscureText: obscure,
        maxLines: maxLines,
        enabled: enabled,
        validator: validator,
        decoration: InputDecoration(
          hintText: label,
          labelText: label,
          floatingLabelBehavior: FloatingLabelBehavior.never,
          prefixIcon: icon == null ? null : Icon(icon),
          suffixIcon: suffix,
          fillColor: const Color(0xFFFAFAFA),
        ),
      ),
    );
  }
}

String? requiredV(String? v) =>
    (v == null || v.trim().isEmpty) ? 'هذا الحقل مطلوب' : null;

String? amountV(String? v) =>
    parseNum(v ?? '') <= 0 ? 'أدخل مبلغاً صحيحاً' : null;

class EmptyView extends StatelessWidget {
  final String text;
  final IconData icon;
  const EmptyView(
      {super.key, this.text = 'لا توجد بيانات', this.icon = Icons.inbox});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 64, color: AppColors.muted.withValues(alpha: .5)),
            const SizedBox(height: 12),
            Text(text,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted, fontSize: 16)),
          ],
        ),
      ),
    );
  }
}

class LoadingView extends StatelessWidget {
  const LoadingView({super.key});
  @override
  Widget build(BuildContext context) =>
      const Center(child: CircularProgressIndicator());
}

/// يبني واجهة من Stream مع حفظ آخر بيانات ناجحة وتحمّل انقطاع Realtime المؤقت
class StreamView<T> extends StatefulWidget {
  final Stream<T> stream;
  final Widget Function(BuildContext, T) builder;
  final T? initialData;
  final VoidCallback? onRetry;
  const StreamView({
    super.key,
    required this.stream,
    required this.builder,
    this.initialData,
    this.onRetry,
  });

  @override
  State<StreamView<T>> createState() => _StreamViewState<T>();
}

class _StreamViewState<T> extends State<StreamView<T>> {
  T? _lastData;
  bool _hasLastData = false;
  int _retryEpoch = 0;

  @override
  void initState() {
    super.initState();
    if (widget.initialData != null) {
      _lastData = widget.initialData;
      _hasLastData = true;
    }
  }

  @override
  void didUpdateWidget(covariant StreamView<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialData != null && !_hasLastData) {
      _lastData = widget.initialData;
      _hasLastData = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<T>(
      key: ValueKey(_retryEpoch),
      stream: widget.stream,
      initialData: widget.initialData,
      builder: (c, s) {
        if (s.hasData) {
          _lastData = s.data;
          _hasLastData = true;
          return widget.builder(c, s.data as T);
        }
        if (s.hasError) {
          // إذا كانت لدينا بيانات سابقة ناجحة لا نهدم الشاشة عند انقطاع البث اللحظي
          if (_hasLastData && _lastData != null) {
            return widget.builder(c, _lastData as T);
          }
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.wifi_off_rounded,
                      size: 52, color: Colors.black38),
                  const SizedBox(height: 12),
                  Text(
                    friendlyError(s.error!),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.black54, fontSize: 14),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () {
                      widget.onRetry?.call();
                      setState(() => _retryEpoch++);
                    },
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
            ),
          );
        }
        if (_hasLastData && _lastData != null) {
          return widget.builder(c, _lastData as T);
        }
        return const LoadingView();
      },
    );
  }
}

/// شعار دائري بالحروف (للشركات والمنتجات)
class LetterLogo extends StatelessWidget {
  final String text;
  final Color color;
  final double size;
  final bool selected;
  final String? providerId;
  const LetterLogo(
      {super.key,
      required this.text,
      required this.color,
      this.size = 56,
      this.selected = false,
      this.providerId});

  /// أيقونات الشركات (مطابقة لصنعاء كاش - جميع الشبكات الـ 8)
  static const _icons = {
    'yemen_mobile': 'assets/operators/yemen_mobile.png',
    'you': 'assets/operators/you.png',
    'sabafon': 'assets/operators/sabafon.png',
    'y': 'assets/operators/y.jpg',
    'landline': 'assets/operators/landline.png',
    'yemen_net': 'assets/operators/adsl.png',
    'aden_net': 'assets/operators/aden_net.png',
    'yemen_4g': 'assets/operators/yemen_4g.png',
  };

  @override
  Widget build(BuildContext context) {
    final t = text.trim();
    final short = t.length <= 4 ? t : t.split(' ').first;
    final icon = _icons[providerId];
    if (icon != null) {
      return AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: size,
        height: size,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white,
          border: Border.all(
              color: selected ? AppColors.accent : color,
              width: selected ? 3 : 1.5),
        ),
        child: ClipOval(
          child: Image.asset(icon,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                    color: color,
                    alignment: Alignment.center,
                    child: Text(short,
                        style: const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.w900)),
                  )),
        ),
      );
    }
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: size,
      height: size,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
            color: selected ? AppColors.accent : color, width: selected ? 3 : 2),
        color: Colors.white,
      ),
      child: Container(
        decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        alignment: Alignment.center,
        child: FittedBox(
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Text(short,
                style: const TextStyle(
                    color: Colors.white, fontWeight: FontWeight.w900)),
          ),
        ),
      ),
    );
  }
}

/// صف عملية (آخر العمليات)
class TxnTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final double amount;
  final bool credit;
  final IconData icon;
  final String status;
  final VoidCallback? onTap;
  const TxnTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.credit,
    required this.icon,
    required this.status,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Color(0xFFE6E6EA))),
        ),
        child: Row(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                gradient: const LinearGradient(
                    colors: [AppColors.primary, AppColors.primaryDark]),
                boxShadow: const [
                  BoxShadow(color: Colors.black12, blurRadius: 6)
                ],
              ),
              child: Icon(icon, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 15)),
                  Text(subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: AppColors.muted, fontSize: 13)),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('${credit ? '+' : '-'}${money(amount)}',
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                        color: credit ? AppColors.success : AppColors.danger,
                        fontWeight: FontWeight.w800,
                        fontSize: 16)),
                Text(TxnStatus.label(status),
                    style: TextStyle(
                        color: TxnStatus.color(status), fontSize: 11)),
              ],
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}

/// شارة الحالة
class StatusChip extends StatelessWidget {
  final String status;
  const StatusChip(this.status, {super.key});
  @override
  Widget build(BuildContext context) {
    final c = TxnStatus.color(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
          color: c.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(20)),
      child: Text(TxnStatus.label(status),
          style:
              TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 12)),
    );
  }
}

/// ورقة سفلية لإدخال نص (ملاحظة/مبلغ)
Future<String?> promptText(BuildContext context,
    {required String title,
    String label = '',
    String initial = '',
    TextInputType? keyboard,
    bool required = false}) async {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        keyboardType: keyboard,
        decoration: InputDecoration(hintText: label),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
        FilledButton(
          onPressed: () {
            if (required && c.text.trim().isEmpty) return;
            Navigator.pop(ctx, c.text.trim());
          },
          child: const Text('حفظ'),
        ),
      ],
    ),
  );
}

/// صف معلومات (عنوان: قيمة)
class InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  const InfoRow(this.label, this.value, {super.key, this.valueColor});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(label,
                style: const TextStyle(color: AppColors.muted, fontSize: 14)),
          ),
          Expanded(
            child: SelectableText(value,
                style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: valueColor ?? AppColors.text)),
          ),
        ],
      ),
    );
  }
}

/// بطاقة بيضاء بحواف دائرية
class WhiteCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final EdgeInsets margin;
  const WhiteCard(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(16),
      this.margin = const EdgeInsets.symmetric(horizontal: 16, vertical: 6)});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: .05),
              blurRadius: 10,
              offset: const Offset(0, 3)),
        ],
      ),
      child: child,
    );
  }
}
