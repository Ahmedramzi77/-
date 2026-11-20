import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/theme.dart';
import '../core/utils.dart';

/// اختيار صورة البطاقة/الجواز (كاميرا أو معرض) مع معاينة.
class DocPicker extends StatefulWidget {
  final void Function(Uint8List bytes, String ext) onPicked;
  final String label;
  const DocPicker(
      {super.key,
      required this.onPicked,
      this.label = 'صورة البطاقة / الجواز'});

  @override
  State<DocPicker> createState() => _DocPickerState();
}

class _DocPickerState extends State<DocPicker> {
  Uint8List? _bytes;

  Future<void> _pick(ImageSource src) async {
    try {
      final x = await ImagePicker()
          .pickImage(source: src, maxWidth: 1600, imageQuality: 80);
      if (x == null) return;
      final b = await x.readAsBytes();
      final name = x.name.toLowerCase();
      final ext = name.endsWith('.png') ? 'png' : 'jpg';
      setState(() => _bytes = b);
      widget.onPicked(b, ext);
    } catch (_) {
      if (mounted) showMsg(context, 'تعذر اختيار الصورة', error: true);
    }
  }

  void _sheet() {
    showModalBottomSheet(
      context: context,
      builder: (c) => SafeArea(
        child: Wrap(children: [
          ListTile(
            leading: const Icon(Icons.photo_camera),
            title: const Text('التقاط بالكاميرا'),
            onTap: () {
              Navigator.pop(c);
              _pick(ImageSource.camera);
            },
          ),
          ListTile(
            leading: const Icon(Icons.photo_library),
            title: const Text('اختيار من المعرض'),
            onTap: () {
              Navigator.pop(c);
              _pick(ImageSource.gallery);
            },
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: _sheet,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        height: 170,
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: const Color(0xFFFAFAFA),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.primary.withValues(alpha: .5)),
        ),
        child: _bytes == null
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.add_a_photo,
                      size: 40, color: AppColors.primary),
                  const SizedBox(height: 8),
                  Text(widget.label,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  const Text('اضغط لإرفاق صورة واضحة',
                      style: TextStyle(color: AppColors.muted, fontSize: 12)),
                ],
              )
            : ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: Image.memory(_bytes!, fit: BoxFit.cover)),
      ),
    );
  }
}

const docTypes = ['بطاقة شخصية', 'جواز سفر', 'بطاقة عائلية', 'سجل تجاري'];

/// اختيار نوع الوثيقة
class DocTypeSelector extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const DocTypeSelector(
      {super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final t in docTypes)
            ChoiceChip(
              label: Text(t),
              selected: value == t,
              selectedColor: AppColors.primary.withValues(alpha: .15),
              onSelected: (_) => onChanged(t),
            ),
        ],
      ),
    );
  }
}
