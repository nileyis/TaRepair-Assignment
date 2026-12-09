import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../models/student_report.dart';
import '../models/report_draft.dart';
import '../providers/student_report_provider.dart';
import '../widgets/report_card.dart';
import '../services/priority_rules.dart';
import '../services/report_local_db.dart';
import '../services/student_report_service.dart';

const List<String> campusPlaces = [
  'Block A',
  'Block B',
  'Block C',
  'Block D',
  'Library',
  'Campus Cafeteria',
  'Sports Complex',
  'Other',
];

class ReportIssueScreen extends StatefulWidget {
  final VoidCallback? onSubmitted;

  const ReportIssueScreen({super.key, this.onSubmitted});

  @override
  State<ReportIssueScreen> createState() => _ReportIssueScreenState();
}

class _ReportIssueScreenState extends State<ReportIssueScreen> {
  var _formKey = GlobalKey<FormState>();
  final _roomController = TextEditingController();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _picker = ImagePicker();
  XFile? _photo;

  String? _category;
  String? _place;
  bool _isSafetyRisk = false;
  bool _blocksRoomUse = false;
  bool _isGettingWorse = false;
  bool _sending = false;
  bool _locating = false;
  double? _latitude;
  double? _longitude;
  Timer? _saveTimer;

  late final ReportLocalDb _localDb;

  @override
  void initState() {
    super.initState();
    _localDb = context.read<StudentReportProvider>().localDb;
    _roomController.addListener(_scheduleSave);
    _titleController.addListener(_scheduleSave);
    _descriptionController.addListener(_scheduleSave);
    _restoreDraft();
  }

  ReportDraft _currentDraft() {
    return ReportDraft(
      category: _category,
      place: _place,
      room: _roomController.text,
      title: _titleController.text,
      description: _descriptionController.text,
      latitude: _latitude,
      longitude: _longitude,
      isSafetyRisk: _isSafetyRisk,
      blocksRoomUse: _blocksRoomUse,
      isGettingWorse: _isGettingWorse,
      photoPath: _photo?.path,
      updatedAt: DateTime.now(),
    );
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 800), _saveDraftNow);
  }

  Future<void> _saveDraftNow() async {
    final draft = _currentDraft();
    if (draft.isEmpty) {
      await _localDb.clearFormDraft();
    } else {
      await _localDb.saveFormDraft(draft);
    }
  }

  Future<void> _restoreDraft() async {
    final draft = await _localDb.getFormDraft();
    if (!mounted || draft == null || draft.isEmpty) return;
    _roomController.text = draft.room;
    _titleController.text = draft.title;
    _descriptionController.text = draft.description;
    setState(() {
      _formKey = GlobalKey<FormState>();
      _category = draft.category;
      _place = draft.place;
      _latitude = draft.latitude;
      _longitude = draft.longitude;
      _isSafetyRisk = draft.isSafetyRisk;
      _blocksRoomUse = draft.blocksRoomUse;
      _isGettingWorse = draft.isGettingWorse;
      _photo = draft.photoPath == null ? null : XFile(draft.photoPath!);
    });
    _showMessage('Your unfinished report was restored.');
  }

  Future<void> _clearForm() async {
    _saveTimer?.cancel();
    _resetForm();
    await _localDb.clearFormDraft();
    if (mounted) _showMessage('Form cleared.');
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _roomController.dispose();
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _addPhoto(ImageSource source) async {
    final file = await _picker.pickImage(
      source: source,
      maxWidth: 1600,
      imageQuality: 80,
    );
    if (file == null) return;
    final size = await file.length();
    if (!mounted) return;
    if (size > StudentReportService.maxPhotoBytes) {
      _showMessage('That photo is too large. Please pick one under 5 MB.');
      return;
    }
    setState(() => _photo = file);
    _scheduleSave();
  }

  Future<void> _useMyLocation() async {
    setState(() => _locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _showMessage('Please turn on location (GPS) on your phone.');
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _showMessage('Location permission was not given.');
        return;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      if (!mounted) return;
      setState(() {
        _latitude = position.latitude;
        _longitude = position.longitude;
      });
      _scheduleSave();
    } catch (e) {
      if (mounted)
        _showMessage('Could not get your location. Please try again.');
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _removeLocation() {
    setState(() {
      _latitude = null;
      _longitude = null;
    });
    _scheduleSave();
  }

  void _choosePhotoSource() {
    showModalBottomSheet(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () {
                Navigator.pop(sheetContext);
                _addPhoto(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () {
                Navigator.pop(sheetContext);
                _addPhoto(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    setState(() => _sending = true);

    final provider = context.read<StudentReportProvider>();
    final draft = _currentDraft();

    try {
      if (!await StudentReportProvider.isOnline()) {
        await provider.queueOffline(draft);
        _saveTimer?.cancel();
        await _localDb.clearFormDraft();
        if (!mounted) return;
        _resetForm();
        _showMessage(
          'No internet. Your report is saved on this phone. Send it from Home when you are back online.',
        );
        return;
      }
      await provider.submit(draft);
      _saveTimer?.cancel();
      await _localDb.clearFormDraft();
      if (!mounted) return;
      _resetForm();
      _showMessage('Report submitted. Thank you!');
      widget.onSubmitted?.call();
    } catch (e) {
      if (!mounted) return;
      _showMessage('Could not send the report. Please try again.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _resetForm() {
    _roomController.clear();
    _titleController.clear();
    _descriptionController.clear();
    setState(() {
      _formKey = GlobalKey<FormState>();
      _category = null;
      _place = null;
      _latitude = null;
      _longitude = null;
      _isSafetyRisk = false;
      _blocksRoomUse = false;
      _isGettingWorse = false;
      _photo = null;
    });
  }

  String? _validateRoom(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Please enter the room or area';
    if (text.length > 100) return 'Please keep it under 100 characters';
    return null;
  }

  String? _validateTitle(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Please enter a title';
    if (text.length < 5) return 'Title must be at least 5 characters';
    return null;
  }

  String? _validateDescription(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Please describe the issue';
    if (text.length < 10)
      return 'Please add a bit more detail (10+ characters)';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Report an Issue'),
        actions: [
          IconButton(
            tooltip: 'Clear form',
            onPressed: _sending ? null : _clearForm,
            icon: const Icon(Icons.delete_sweep_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const _FieldLabel('Issue Category', required: true),
              DropdownButtonFormField<String>(
                initialValue: _category,
                hint: const Text('Select a category'),
                items: reportCategories
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (value) {
                  setState(() => _category = value);
                  _scheduleSave();
                },
                validator: (value) =>
                    value == null ? 'Please choose a category' : null,
              ),
              const SizedBox(height: 16),
              const _FieldLabel('Location', required: true),
              DropdownButtonFormField<String>(
                initialValue: _place,
                hint: const Text('Select a block or place'),
                items: campusPlaces
                    .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                    .toList(),
                onChanged: (value) {
                  setState(() => _place = value);
                  _scheduleSave();
                },
                validator: (value) =>
                    value == null ? 'Please choose a block or place' : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _roomController,
                decoration: const InputDecoration(
                  hintText: 'Room or area, e.g. Room B105',
                ),
                validator: _validateRoom,
              ),
              const SizedBox(height: 8),
              if (_latitude == null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: _locating ? null : _useMyLocation,
                    icon: _locating
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.my_location),
                    label: Text(
                      _locating ? 'Finding you...' : 'Use my location (GPS)',
                    ),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.only(left: 12),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.location_on,
                        color: Colors.green,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'GPS attached (${_latitude!.toStringAsFixed(5)}, ${_longitude!.toStringAsFixed(5)})',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove location',
                        onPressed: _removeLocation,
                        icon: const Icon(Icons.close, size: 18),
                      ),
                    ],
                  ),
                ),
              _SimilarReports(category: _category, place: _place),
              const SizedBox(height: 16),
              const _FieldLabel('Issue Title', required: true),
              TextFormField(
                controller: _titleController,
                maxLength: 100,
                decoration: const InputDecoration(
                  hintText: 'e.g., Broken light',
                ),
                validator: _validateTitle,
              ),
              const SizedBox(height: 8),
              const _FieldLabel('Description', required: true),
              TextFormField(
                controller: _descriptionController,
                maxLength: 500,
                maxLines: 4,
                decoration: const InputDecoration(
                  hintText: 'Describe the issue in detail...',
                ),
                validator: _validateDescription,
              ),
              const SizedBox(height: 8),
              const _FieldLabel('Quick Questions'),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Is it a safety risk?'),
                      subtitle: const Text(
                        'e.g. exposed wires, sparks, water near sockets',
                      ),
                      value: _isSafetyRisk,
                      onChanged: (v) {
                        setState(() => _isSafetyRisk = v);
                        _scheduleSave();
                      },
                    ),
                    SwitchListTile(
                      title: const Text('Does it stop the room being used?'),
                      value: _blocksRoomUse,
                      onChanged: (v) {
                        setState(() => _blocksRoomUse = v);
                        _scheduleSave();
                      },
                    ),
                    SwitchListTile(
                      title: const Text('Is it getting worse?'),
                      value: _isGettingWorse,
                      onChanged: (v) {
                        setState(() => _isGettingWorse = v);
                        _scheduleSave();
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const _FieldLabel('Add a Photo (Optional)'),
              SizedBox(
                height: 88,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    if (_photo == null)
                      _AddPhotoTile(onTap: _choosePhotoSource)
                    else
                      _PhotoThumb(
                        file: _photo!,
                        onRemove: () {
                          setState(() => _photo = null);
                          _scheduleSave();
                        },
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _sending ? null : _submit,
                icon: _sending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send),
                label: Text(_sending ? 'Sending...' : 'Submit Report'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String text;
  final bool required;

  const _FieldLabel(this.text, {this.required = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text.rich(
        TextSpan(
          text: text,
          style: const TextStyle(fontWeight: FontWeight.w600),
          children: [
            if (required)
              const TextSpan(
                text: ' *',
                style: TextStyle(color: Colors.red),
              ),
          ],
        ),
      ),
    );
  }
}

class _SimilarReports extends StatelessWidget {
  final String? category;
  final String? place;

  const _SimilarReports({required this.category, required this.place});

  @override
  Widget build(BuildContext context) {
    if (category == null && place == null) return const SizedBox.shrink();

    final provider = context.watch<StudentReportProvider>();
    bool samePlace(StudentReport r) =>
        place != null && r.location.startsWith(place!);
    bool sameCategory(StudentReport r) =>
        category != null && r.category == category;

    final matches =
        provider.communityReports
            .where((r) => !r.isResolved && (samePlace(r) || sameCategory(r)))
            .toList()
          ..sort((a, b) {
            final aBoth = samePlace(a) && sameCategory(a) ? 0 : 1;
            final bBoth = samePlace(b) && sameCategory(b) ? 0 : 1;
            return aBoth.compareTo(bBoth);
          });

    if (matches.isEmpty) return const SizedBox.shrink();

    final primary = Theme.of(context).colorScheme.primary;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: primary.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline, color: primary, size: 20),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Similar reports already sent',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          const Text(
            'If one of these is your issue, tap Me too instead of reporting it again.',
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
          const SizedBox(height: 8),
          for (final report in matches.take(3))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ReportCard(
                report: report,
                showMeToo: true,
                onMeToo: provider.canConfirm(report)
                    ? () => provider.confirm(report)
                    : null,
              ),
            ),
        ],
      ),
    );
  }
}

class _AddPhotoTile extends StatelessWidget {
  final VoidCallback onTap;

  const _AddPhotoTile({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 80,
        height: 80,
        margin: const EdgeInsets.only(right: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade400),
        ),
        child: const Icon(Icons.add, size: 32),
      ),
    );
  }
}

class _PhotoThumb extends StatelessWidget {
  final XFile file;
  final VoidCallback onRemove;

  const _PhotoThumb({required this.file, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.file(
              File(file.path),
              width: 80,
              height: 80,
              fit: BoxFit.cover,
            ),
          ),
          Positioned(
            top: 2,
            right: 2,
            child: GestureDetector(
              onTap: onRemove,
              child: const CircleAvatar(
                radius: 11,
                backgroundColor: Colors.black87,
                child: Icon(Icons.close, size: 14, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
