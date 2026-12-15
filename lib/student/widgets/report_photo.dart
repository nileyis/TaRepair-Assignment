import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/student_report_provider.dart';

class ReportPhoto extends StatefulWidget {
  final String path;
  final double? width;
  final double? height;

  const ReportPhoto(this.path, {super.key, this.width, this.height});

  @override
  State<ReportPhoto> createState() => _ReportPhotoState();
}

class _ReportPhotoState extends State<ReportPhoto> {
  Future<String>? _url;

  bool get _isRemote => widget.path.startsWith('v2/');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isRemote && _url == null) {
      _url = context.read<StudentReportProvider>().photoUrl(widget.path);
    }
  }

  Widget _placeholder(IconData icon) => Container(
    width: widget.width,
    height: widget.height,
    color: Theme.of(context).colorScheme.surfaceContainerHighest,
    child: Icon(icon),
  );

  @override
  Widget build(BuildContext context) {
    if (!_isRemote) {
      return Image.file(
        File(widget.path),
        width: widget.width,
        height: widget.height,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stack) =>
            _placeholder(Icons.broken_image_outlined),
      );
    }
    return FutureBuilder<String>(
      future: _url,
      builder: (context, snapshot) {
        if (snapshot.hasError) return _placeholder(Icons.broken_image_outlined);
        if (!snapshot.hasData) return _placeholder(Icons.image_outlined);
        return Image.network(
          snapshot.data!,
          width: widget.width,
          height: widget.height,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stack) =>
              _placeholder(Icons.broken_image_outlined),
        );
      },
    );
  }
}
