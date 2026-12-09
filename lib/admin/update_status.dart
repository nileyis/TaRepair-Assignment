import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import '../models/report.dart';
import '../services/admin_service.dart';
import '../widgets/admin_widgets.dart';

class UpdateStatus extends StatefulWidget {
  final AdminService service;
  final Report report;
  const UpdateStatus({super.key, required this.service, required this.report});
  @override
  State<UpdateStatus> createState() => _UpdateStatusState();
}

class _UpdateStatusState extends State<UpdateStatus> {
  final form = GlobalKey<FormState>();
  final remarks = TextEditingController();
  bool resolve = false,
      saving = false,
      dirty = false,
      allowExit = false,
      picking = false;
  XFile? image;
  Uint8List? preview;
  Report get r => widget.report;
  @override
  void dispose() {
    remarks.dispose();
    super.dispose();
  }

  Future<void> pick(ImageSource source) async {
    if (picking || saving) return;
    setState(() => picking = true);
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      final ext = picked.name.split('.').last.toLowerCase();
      if (bytes.isEmpty ||
          bytes.length > 5 * 1024 * 1024 ||
          !['jpg', 'jpeg', 'png', 'webp'].contains(ext))
        throw StateError('Select a JPEG, PNG or WebP image up to 5 MiB.');
      if (mounted)
        setState(() {
          image = picked;
          preview = bytes;
          dirty = true;
        });
    } catch (e) {
      if (mounted) feedback(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  Future<void> leave() async {
    if (saving || picking) return;
    if (!dirty ||
        await confirmAction(
          context,
          'Discard changes?',
          'Unsaved status changes will be lost.',
        )) {
      if (mounted) {
        setState(() => allowExit = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) Navigator.pop(context);
        });
      }
    }
  }

  Future<void> save() async {
    if (saving || !form.currentState!.validate()) return;
    final msg =
        r.reference +
        '\nCurrent: ' +
        r.status +
        '\nNew: ' +
        (resolve ? 'Resolved' : 'In Progress') +
        '\nRemarks: ' +
        remarks.text.trim() +
        '\nEvidence: ' +
        (image?.name ?? 'None') +
        (resolve ? '\nResolved reports become read-only.' : '');
    if (!await confirmAction(
      context,
      resolve ? 'Resolve report?' : 'Record progress?',
      msg,
    ))
      return;
    if (!mounted) return;
    setState(() => saving = true);
    try {
      await widget.service.update(
        r,
        resolve,
        remarks.text.trim(),
        resolve ? image : null,
      );
      if (!mounted) return;
      feedback(context, resolve ? 'Report resolved.' : 'Progress recorded.');
      setState(() => allowExit = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pop(context, true);
      });
    } catch (e) {
      if (mounted) feedback(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: allowExit || (!dirty && !saving && !picking),
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop) leave();
    },
    child: Scaffold(
      appBar: AppBar(title: const Text('Update report status')),
      body: SafeArea(
        child: Form(
          key: form,
          onChanged: () {
            if (!dirty) setState(() => dirty = true);
          },
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Section(
                      r.reference,
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.title,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          Text((r.team ?? 'Unassigned') + ' · ' + r.deadline),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            children: [
                              StatusBadge(r.status),
                              if (r.priority != null) StatusBadge(r.priority!),
                              if (r.overdue) const StatusBadge('Overdue'),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Section(
                      'Action',
                      Column(
                        children: [
                          SegmentedButton<bool>(
                            segments: const [
                              ButtonSegment(
                                value: false,
                                label: Text('Progress'),
                                icon: Icon(Icons.update),
                              ),
                              ButtonSegment(
                                value: true,
                                label: Text('Resolve'),
                                icon: Icon(Icons.check_circle_outline),
                              ),
                            ],
                            selected: {resolve},
                            onSelectionChanged: saving
                                ? null
                                : (v) => setState(() {
                                    resolve = v.first;
                                    dirty = true;
                                    if (!resolve) {
                                      image = null;
                                      preview = null;
                                    }
                                  }),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            resolve
                                ? 'Mark the issue as completed. This is the final status.'
                                : 'Record a maintenance update without closing the report.',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: remarks,
                      enabled: !saving,
                      maxLines: 5,
                      maxLength: 1000,
                      decoration: InputDecoration(
                        labelText: resolve
                            ? 'Completion remarks'
                            : 'Progress remarks',
                      ),
                      validator: (v) => (v?.trim().length ?? 0) < 3
                          ? 'Enter meaningful remarks'
                          : null,
                    ),
                    if (resolve)
                      Section(
                        'Completion evidence (optional)',
                        Column(
                          children: [
                            if (preview != null) ...[
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Image.memory(
                                  preview!,
                                  height: 180,
                                  width: double.infinity,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              TextButton(
                                onPressed: saving
                                    ? null
                                    : () => setState(() {
                                        image = null;
                                        preview = null;
                                        dirty = true;
                                      }),
                                child: const Text('Remove image'),
                              ),
                            ],
                            Wrap(
                              spacing: 8,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: saving || picking
                                      ? null
                                      : () => pick(ImageSource.camera),
                                  icon: const Icon(Icons.photo_camera_outlined),
                                  label: const Text('Camera'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: saving || picking
                                      ? null
                                      : () => pick(ImageSource.gallery),
                                  icon: const Icon(
                                    Icons.photo_library_outlined,
                                  ),
                                  label: const Text('Gallery'),
                                ),
                              ],
                            ),
                            const Text('JPEG, PNG or WebP · Maximum 5 MiB'),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              ActionFooter(
                children: [
                  FilledButton(
                    onPressed: saving || picking ? null : save,
                    child: Text(
                      saving
                          ? 'Saving...'
                          : resolve
                          ? 'Resolve report'
                          : 'Record progress',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
