import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image/image.dart' as img;
import '../../core/data/vbg_work_catalog.dart';
import '../../core/models/panchayat_model.dart';
import '../../core/models/scheme_entry_model.dart';
import '../../core/models/user_model.dart';
import '../../core/services/excel_service.dart';
import '../../core/services/firestore_service.dart';
import '../../core/services/pdf_service.dart';

class _PhotoSlot {
  final TextEditingController latCtrl;
  final TextEditingController lngCtrl;
  String base64Jpg;

  _PhotoSlot({
    String lat = '',
    String lng = '',
    this.base64Jpg = '',
  })  : latCtrl = TextEditingController(text: lat),
        lngCtrl = TextEditingController(text: lng);

  void dispose() {
    latCtrl.dispose();
    lngCtrl.dispose();
  }
}

class SchemeEntryFormScreen extends StatefulWidget {
  final UserModel currentUser;
  final PanchayatModel panchayat;
  final SchemeEntryModel? existingEntry;

  const SchemeEntryFormScreen({
    super.key,
    required this.currentUser,
    required this.panchayat,
    this.existingEntry,
  });

  @override
  State<SchemeEntryFormScreen> createState() => _SchemeEntryFormScreenState();
}

class _SchemeEntryFormScreenState extends State<SchemeEntryFormScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  final ExcelService _excelService = ExcelService();
  final PdfService _pdfService = PdfService();

  bool get _isOffice => widget.currentUser.canManageOfficeSchemes;

  // Columns A-P
  late final TextEditingController _districtCtrl;
  late final TextEditingController _blockCtrl;
  late final TextEditingController _gpCtrl;
  late final TextEditingController _sansadCtrl;
  late final TextEditingController _serialCtrl;
  late final TextEditingController _schemeNameCtrl;
  late final TextEditingController _priorityCtrl;
  late final TextEditingController _villageCtrl;
  late final TextEditingController _atFlagCtrl;
  late final TextEditingController _fromFlagCtrl;
  late final TextEditingController _startLocCtrl;
  late final TextEditingController _toFlagCtrl; // Col L (Office only)
  late final TextEditingController _endLocCtrl;
  late final TextEditingController _jlCtrl;
  late final TextEditingController _khatianCtrl;
  late final TextEditingController _plotCtrl;

  // Columns Q-AN (Office Staff & GP Admin ONLY)
  late String _ibsCommunity;
  late final TextEditingController _jcFlagCtrl;
  late final TextEditingController _ibsJcNoCtrl;
  late final TextEditingController _nameFlagCtrl;
  late final TextEditingController _ibsHolderCtrl;
  late final TextEditingController _masterCatSlCtrl;
  String _selectedMasterCat = '';
  String _selectedSubCat = '';
  String _selectedWorkName = '';
  late String _isConvergence;
  late final TextEditingController _convDeptCtrl;
  late final TextEditingController _convTypeCtrl;
  late final TextEditingController _convAmountCtrl;
  late final TextEditingController _estPdCtrl;
  late final TextEditingController _estWageCtrl;
  late final TextEditingController _estMatCtrl;
  late final TextEditingController _totalCostCtrl;
  late final TextEditingController _outputCtrl;
  late final TextEditingController _inspectedByCtrl;
  late final TextEditingController _verifiedByCtrl;
  late String _tangibleAsset;
  late final TextEditingController _familiesCtrl;
  late String _isGovtLand;
  late String _anyLitigation;

  // Columns AW-BB (Dimensions)
  late final TextEditingController _exLenCtrl;
  late final TextEditingController _exWidCtrl;
  late final TextEditingController _exHeiCtrl;
  late final TextEditingController _prLenCtrl;
  late final TextEditingController _prWidCtrl;
  late final TextEditingController _prHeiCtrl;

  final List<_PhotoSlot> _photoSlots = [];
  bool _loadingPhotos = false;
  bool _saving = false;
  bool _exporting = false;
  String? _savedEntryId;

  @override
  void initState() {
    super.initState();
    final e = widget.existingEntry;
    _savedEntryId = e?.id.isEmpty == true ? null : e?.id;

    _districtCtrl = TextEditingController(
        text: e?.districtName.isNotEmpty == true
            ? e!.districtName
            : widget.panchayat.district);
    _blockCtrl = TextEditingController(
        text: e?.blockName.isNotEmpty == true
            ? e!.blockName
            : widget.panchayat.block);
    _gpCtrl = TextEditingController(
        text: e?.gpName.isNotEmpty == true ? e!.gpName : widget.panchayat.name);
    _sansadCtrl = TextEditingController(text: e?.sansadNo ?? '');
    _serialCtrl = TextEditingController(text: e?.schemeSerialNo ?? '');
    _schemeNameCtrl = TextEditingController(text: e?.schemeName ?? '');
    _priorityCtrl = TextEditingController(text: e?.prioritySlNo ?? '');
    _villageCtrl = TextEditingController(text: e?.locationVillage ?? '');
    _atFlagCtrl = TextEditingController(text: e?.atFlag ?? '');
    _fromFlagCtrl = TextEditingController(text: e?.fromFlag ?? '');
    _startLocCtrl = TextEditingController(text: e?.startLocation ?? '');
    _toFlagCtrl = TextEditingController(text: e?.toFlag ?? 'to');
    _endLocCtrl = TextEditingController(text: e?.endLocation ?? '');
    _jlCtrl = TextEditingController(text: e?.jlNo ?? '');
    _khatianCtrl = TextEditingController(text: e?.khatianNo ?? '');
    _plotCtrl = TextEditingController(text: e?.plotNo ?? '');

    _ibsCommunity = e?.ibsCommunity ?? '';
    _jcFlagCtrl = TextEditingController(text: e?.jcFlag ?? '');
    _ibsJcNoCtrl = TextEditingController(text: e?.ibsJobCardNo ?? '');
    _nameFlagCtrl = TextEditingController(text: e?.nameFlag ?? '');
    _ibsHolderCtrl = TextEditingController(text: e?.ibsHolderName ?? '');
    _masterCatSlCtrl = TextEditingController(text: e?.masterCategorySlNo ?? '');
    _selectedMasterCat = e?.masterCategory ?? '';
    _selectedSubCat = e?.subCategory ?? '';
    _selectedWorkName = e?.workName ?? '';
    _isConvergence = (e?.isConvergence == 'Y') ? 'Y' : 'N';
    _convDeptCtrl = TextEditingController(text: e?.convergenceDept ?? 'NA');
    _convTypeCtrl = TextEditingController(text: e?.convergenceType ?? 'N/A');
    _convAmountCtrl =
        TextEditingController(text: e?.convergenceAmount ?? 'NA');
    _estPdCtrl = TextEditingController(text: e?.estimatedPd ?? '0');
    _estWageCtrl = TextEditingController(text: e?.estimatedWage ?? '0');
    _estMatCtrl =
        TextEditingController(text: e?.estimatedMaterialCost ?? '0');
    _totalCostCtrl = TextEditingController(text: e?.totalSchemeCost ?? '0');
    _outputCtrl = TextEditingController(text: e?.outputGenerated ?? '');
    _inspectedByCtrl = TextEditingController(text: e?.inspectedBy ?? '');
    _verifiedByCtrl = TextEditingController(text: e?.verifiedBy ?? '');
    _tangibleAsset =
        (e?.tangibleVisibleAsset.toUpperCase() == 'NO') ? 'NO' : 'YES';
    _familiesCtrl = TextEditingController(text: e?.livelihoodFamilies ?? '');
    _isGovtLand = (e?.isGovtLand.toUpperCase() == 'NO') ? 'NO' : 'YES';
    _anyLitigation = (e?.anyLitigation.toUpperCase() == 'YES') ? 'YES' : 'NO';

    _exLenCtrl = TextEditingController(text: e?.existingLength ?? '');
    _exWidCtrl = TextEditingController(text: e?.existingWidth ?? '');
    _exHeiCtrl = TextEditingController(text: e?.existingHeight ?? '');
    _prLenCtrl = TextEditingController(text: e?.proposedLength ?? '');
    _prWidCtrl = TextEditingController(text: e?.proposedWidth ?? '');
    _prHeiCtrl = TextEditingController(text: e?.proposedHeight ?? '');

    if (e != null && e.id.isNotEmpty) {
      _loadExistingPhotos(e.id);
    } else {
      _photoSlots.add(_PhotoSlot());
    }
  }

  Future<void> _loadExistingPhotos(String entryId) async {
    setState(() => _loadingPhotos = true);
    try {
      final loaded = await _firestoreService.fetchSchemeEntryPhotos(
        widget.panchayat.id,
        entryId,
      );
      if (mounted) {
        setState(() {
          for (final s in _photoSlots) {
            s.dispose();
          }
          _photoSlots.clear();
          if (loaded.isEmpty) {
            _photoSlots.add(_PhotoSlot(
              lat: widget.existingEntry?.lat1 ?? '',
              lng: widget.existingEntry?.long1 ?? '',
            ));
          } else {
            for (final p in loaded) {
              _photoSlots.add(_PhotoSlot(
                lat: p.lat,
                lng: p.lng,
                base64Jpg: p.base64Jpg,
              ));
            }
          }
          _loadingPhotos = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          if (_photoSlots.isEmpty) _photoSlots.add(_PhotoSlot());
          _loadingPhotos = false;
        });
      }
    }
  }

  @override
  void dispose() {
    for (final c in [
      _districtCtrl,
      _blockCtrl,
      _gpCtrl,
      _sansadCtrl,
      _serialCtrl,
      _schemeNameCtrl,
      _priorityCtrl,
      _villageCtrl,
      _atFlagCtrl,
      _fromFlagCtrl,
      _startLocCtrl,
      _toFlagCtrl,
      _endLocCtrl,
      _jlCtrl,
      _khatianCtrl,
      _plotCtrl,
      _jcFlagCtrl,
      _ibsJcNoCtrl,
      _nameFlagCtrl,
      _ibsHolderCtrl,
      _masterCatSlCtrl,
      _convDeptCtrl,
      _convTypeCtrl,
      _convAmountCtrl,
      _estPdCtrl,
      _estWageCtrl,
      _estMatCtrl,
      _totalCostCtrl,
      _outputCtrl,
      _inspectedByCtrl,
      _verifiedByCtrl,
      _familiesCtrl,
      _exLenCtrl,
      _exWidCtrl,
      _exHeiCtrl,
      _prLenCtrl,
      _prWidCtrl,
      _prHeiCtrl,
    ]) {
      c.dispose();
    }
    for (final s in _photoSlots) {
      s.dispose();
    }
    super.dispose();
  }

  Future<void> _pickPhoto(int index) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final bytes = result.files.first.bytes ??
          await readFileBytesFromPath(result.files.first.path);
      if (bytes == null) return;

      final compressed = _compressJpeg(bytes);
      setState(() {
        _photoSlots[index].base64Jpg = base64Encode(compressed);
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Photo upload error: $e')),
      );
    }
  }

  Uint8List _compressJpeg(Uint8List rawBytes) {
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) return rawBytes;
    final resized =
        decoded.width > 800 ? img.copyResize(decoded, width: 800) : decoded;
    return Uint8List.fromList(img.encodeJpg(resized, quality: 65));
  }

  Future<void> _captureGps(int index) async {
    try {
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Location permission দিন অথবা Lat/Long হাতে লিখুন।'),
          ),
        );
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      setState(() {
        _photoSlots[index].latCtrl.text = pos.latitude.toStringAsFixed(6);
        _photoSlots[index].lngCtrl.text = pos.longitude.toStringAsFixed(6);
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('GPS পাওয়া যায়নি (হাতে লিখুন): $e')),
      );
    }
  }

  void _recalcTotalCost() {
    final w = double.tryParse(_estWageCtrl.text.trim()) ?? 0;
    final m = double.tryParse(_estMatCtrl.text.trim()) ?? 0;
    _totalCostCtrl.text = (w + m).toStringAsFixed(2);
  }

  List<SchemePhotoItem> _collectValidPhotos() {
    final list = <SchemePhotoItem>[];
    for (int i = 0; i < _photoSlots.length; i++) {
      final slot = _photoSlots[i];
      if (slot.base64Jpg.isNotEmpty) {
        list.add(SchemePhotoItem(
          index: list.length,
          lat: slot.latCtrl.text.trim(),
          lng: slot.lngCtrl.text.trim(),
          base64Jpg: slot.base64Jpg,
        ));
      }
    }
    return list;
  }

  SchemeEntryModel _buildModel(List<SchemePhotoItem> photos) {
    String latAt(int idx) => idx < _photoSlots.length
        ? _photoSlots[idx].latCtrl.text.trim()
        : '';
    String lngAt(int idx) => idx < _photoSlots.length
        ? _photoSlots[idx].lngCtrl.text.trim()
        : '';

    final e = widget.existingEntry;
    final status = _isOffice && _selectedWorkName.isNotEmpty
        ? 'office_completed'
        : (e?.status ?? 'submitted_by_user');

    return SchemeEntryModel(
      id: _savedEntryId ?? '',
      districtName: _districtCtrl.text,
      blockName: _blockCtrl.text,
      gpName: _gpCtrl.text,
      sansadNo: _sansadCtrl.text,
      schemeSerialNo: _serialCtrl.text,
      schemeName: _schemeNameCtrl.text,
      prioritySlNo: _priorityCtrl.text,
      locationVillage: _villageCtrl.text,
      atFlag: _atFlagCtrl.text,
      fromFlag: _fromFlagCtrl.text,
      startLocation: _startLocCtrl.text,
      toFlag: _isOffice ? _toFlagCtrl.text : (e?.toFlag ?? 'to'),
      endLocation: _endLocCtrl.text,
      jlNo: _jlCtrl.text,
      khatianNo: _khatianCtrl.text,
      plotNo: _plotCtrl.text,
      ibsCommunity: _ibsCommunity,
      jcFlag: _jcFlagCtrl.text,
      ibsJobCardNo: _ibsJcNoCtrl.text,
      nameFlag: _nameFlagCtrl.text,
      ibsHolderName: _ibsHolderCtrl.text,
      masterCategorySlNo: _masterCatSlCtrl.text,
      masterCategory: _selectedMasterCat,
      subCategory: _selectedSubCat,
      workName: _selectedWorkName,
      isConvergence: _isConvergence,
      convergenceDept: _convDeptCtrl.text,
      convergenceType: _convTypeCtrl.text,
      convergenceAmount: _convAmountCtrl.text,
      estimatedPd: _estPdCtrl.text,
      estimatedWage: _estWageCtrl.text,
      estimatedMaterialCost: _estMatCtrl.text,
      totalSchemeCost: _totalCostCtrl.text,
      outputGenerated: _outputCtrl.text,
      inspectedBy: _inspectedByCtrl.text,
      verifiedBy: _verifiedByCtrl.text,
      tangibleVisibleAsset: _tangibleAsset,
      livelihoodFamilies: _familiesCtrl.text,
      isGovtLand: _isGovtLand,
      anyLitigation: _anyLitigation,
      lat1: latAt(0),
      long1: lngAt(0),
      lat2: latAt(1),
      long2: lngAt(1),
      lat3: latAt(2),
      long3: lngAt(2),
      lat4: latAt(3),
      long4: lngAt(3),
      existingLength: _exLenCtrl.text,
      existingWidth: _exWidCtrl.text,
      existingHeight: _exHeiCtrl.text,
      proposedLength: _prLenCtrl.text,
      proposedWidth: _prWidCtrl.text,
      proposedHeight: _prHeiCtrl.text,
      photoCount: photos.length,
      status: status,
      submittedByUid: e?.submittedByUid ?? widget.currentUser.uid,
      submittedByUserId: e?.submittedByUserId ?? widget.currentUser.userId,
      submittedByName: e?.submittedByName ?? widget.currentUser.userName,
      officeUpdatedBy: _isOffice ? widget.currentUser.userId : (e?.officeUpdatedBy ?? ''),
    );
  }

  Future<bool> _saveEntry() async {
    if (_schemeNameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('দয়া করে Scheme Name (Column F) দিন।')),
      );
      return false;
    }

    final validPhotos = _collectValidPhotos();
    if (validPhotos.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Colors.red,
          content: Text('কমপক্ষে ১টি এবং সর্বোচ্চ ৪টি সাইটের Photo আপলোড করুন।'),
        ),
      );
      return false;
    }

    setState(() => _saving = true);
    try {
      final model = _buildModel(validPhotos);
      final id = await _firestoreService.saveSchemeEntry(
        gpId: widget.panchayat.id,
        entry: model,
        photos: validPhotos,
        actor: widget.currentUser,
      );
      setState(() {
        _savedEntryId = id;
        _saving = false;
      });
      if (!mounted) return true;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Colors.green,
          content: Text('Scheme Entry সফলভাবে সেভ হয়েছে!'),
        ),
      );
      return true;
    } catch (e) {
      setState(() => _saving = false);
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.red, content: Text('Save ব্যর্থ: $e')),
      );
      return false;
    }
  }

  Future<void> _exportPdf() async {
    final validPhotos = _collectValidPhotos();
    if (validPhotos.isEmpty || _schemeNameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('PDF ডাউনলোডের আগে Scheme Name ও কমপক্ষে ১টি Photo দিন।'),
        ),
      );
      return;
    }

    setState(() => _exporting = true);
    try {
      final model = _buildModel(validPhotos);
      final res = await _pdfService.generateSchemeEntryPdf(
        panchayat: widget.panchayat,
        entry: model,
        photos: validPhotos,
        includeOfficeFields: _isOffice,
        filePrefix: '${widget.panchayat.code}_${widget.currentUser.userId}',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.green.shade700,
          content: Text(res.isWebDownload
              ? 'Scheme PDF ডাউনলোড হয়েছে: ${res.fileName}'
              : 'Scheme PDF সেভ হয়েছে: ${res.path}'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.red, content: Text('PDF Error: $e')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _exportExcel() async {
    if (!_isOffice) return;
    setState(() => _exporting = true);
    try {
      final model = _buildModel(_collectValidPhotos());
      final res = await _excelService.generateSchemeEntriesExcel(
        filePrefix: '${widget.panchayat.code}_${widget.currentUser.userId}',
        entries: [model],
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.green.shade700,
          content: Text(res.isWebDownload
              ? 'Excel ডাউনলোড হয়েছে: ${res.fileName}'
              : 'Excel সেভ হয়েছে: ${res.path}'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.red, content: Text('Excel Error: $e')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Widget _field(TextEditingController ctrl, String label,
      {TextInputType? type, VoidCallback? onChanged}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: ctrl,
        keyboardType: type,
        onChanged: onChanged != null ? (_) => onChanged() : null,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const saffronPrimary = Color(0xFFE65100);

    final masterCategories = <String>{
      for (final w in kVbgWorks) w.masterCategory,
    }.toList();

    final subCategories = <String>{
      for (final w in kVbgWorks)
        if (_selectedMasterCat.isEmpty || w.masterCategory == _selectedMasterCat)
          w.subCategory,
    }.toList();

    final works = kVbgWorks.where((w) {
      if (_selectedMasterCat.isNotEmpty &&
          w.masterCategory != _selectedMasterCat) {
        return false;
      }
      if (_selectedSubCat.isNotEmpty && w.subCategory != _selectedSubCat) {
        return false;
      }
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isOffice
              ? 'Scheme Entry (Office Q–AN + Excel)'
              : 'Scheme Entry Form (PDF Only)',
        ),
        backgroundColor: saffronPrimary,
        foregroundColor: Colors.white,
      ),
      body: _loadingPhotos
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _sectionHeader(
                        '1. Scheme & Location Details (A–P)',
                        Icons.location_on,
                      ),
                      Row(
                        children: [
                          Expanded(child: _field(_districtCtrl, 'District Name (A)')),
                          const SizedBox(width: 8),
                          Expanded(child: _field(_blockCtrl, 'Block Name (B)')),
                        ],
                      ),
                      Row(
                        children: [
                          Expanded(child: _field(_gpCtrl, 'GP Name (C)')),
                          const SizedBox(width: 8),
                          Expanded(child: _field(_sansadCtrl, 'Sansad No. (D)')),
                        ],
                      ),
                      Row(
                        children: [
                          Expanded(
                              child: _field(_serialCtrl, 'Scheme Serial No. (E)')),
                          const SizedBox(width: 8),
                          Expanded(
                              child: _field(_priorityCtrl, 'Priority Sl. No. (G)')),
                        ],
                      ),
                      _field(_schemeNameCtrl, 'Scheme Name (F) *'),
                      _field(_villageCtrl,
                          'At the Location (Village/Mouza Name) (H)'),
                      Row(
                        children: [
                          Expanded(child: _field(_atFlagCtrl, 'At flag (I)')),
                          const SizedBox(width: 8),
                          Expanded(child: _field(_fromFlagCtrl, 'from flag (J)')),
                        ],
                      ),
                      _field(_startLocCtrl, 'Start Location (K)'),
                      if (_isOffice) _field(_toFlagCtrl, 'to flag (L) [Office]'),
                      _field(_endLocCtrl, 'End Location (M)'),
                      Row(
                        children: [
                          Expanded(child: _field(_jlCtrl, 'JL No. (N)')),
                          const SizedBox(width: 8),
                          Expanded(child: _field(_khatianCtrl, 'Khatian No. (O)')),
                          const SizedBox(width: 8),
                          Expanded(child: _field(_plotCtrl, 'Plot No. (P)')),
                        ],
                      ),

                      const SizedBox(height: 12),
                      _sectionHeader(
                        '2. Measurements in Meters (AW–BB)',
                        Icons.straighten,
                      ),
                      Row(
                        children: [
                          Expanded(
                              child: _field(_exLenCtrl, 'Existing Length (M)',
                                  type: TextInputType.number)),
                          const SizedBox(width: 8),
                          Expanded(
                              child: _field(_exWidCtrl, 'Existing Width (M)',
                                  type: TextInputType.number)),
                          const SizedBox(width: 8),
                          Expanded(
                              child: _field(_exHeiCtrl, 'Existing Height (M)',
                                  type: TextInputType.number)),
                        ],
                      ),
                      Row(
                        children: [
                          Expanded(
                              child: _field(_prLenCtrl, 'Proposed Length (M)',
                                  type: TextInputType.number)),
                          const SizedBox(width: 8),
                          Expanded(
                              child: _field(_prWidCtrl, 'Proposed Width (M)',
                                  type: TextInputType.number)),
                          const SizedBox(width: 8),
                          Expanded(
                              child: _field(_prHeiCtrl, 'Proposed Height (M)',
                                  type: TextInputType.number)),
                        ],
                      ),

                      const SizedBox(height: 12),
                      _sectionHeader(
                        '3. Site Photos with Lat / Long (Min 1, Max 4)',
                        Icons.add_a_photo,
                      ),
                      for (int i = 0; i < _photoSlots.length; i++)
                        Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Photo ${i + 1} (Lat/Long ${i + 1})',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold),
                                    ),
                                    if (_photoSlots.length > 1)
                                      IconButton(
                                        icon: const Icon(Icons.delete,
                                            color: Colors.red),
                                        onPressed: () {
                                          setState(() {
                                            _photoSlots[i].dispose();
                                            _photoSlots.removeAt(i);
                                          });
                                        },
                                      ),
                                  ],
                                ),
                                Row(
                                  children: [
                                    ElevatedButton.icon(
                                      icon: const Icon(Icons.photo_library),
                                      label: Text(
                                        _photoSlots[i].base64Jpg.isEmpty
                                            ? 'Upload Photo'
                                            : 'Change Photo',
                                      ),
                                      onPressed: () => _pickPhoto(i),
                                    ),
                                    const SizedBox(width: 10),
                                    OutlinedButton.icon(
                                      icon: const Icon(Icons.my_location),
                                      label: const Text('Get GPS'),
                                      onPressed: () => _captureGps(i),
                                    ),
                                  ],
                                ),
                                if (_photoSlots[i].base64Jpg.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.memory(
                                      base64Decode(_photoSlots[i].base64Jpg),
                                      height: 140,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _field(_photoSlots[i].latCtrl,
                                          'Lat ${i + 1}'),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: _field(_photoSlots[i].lngCtrl,
                                          'Long ${i + 1}'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (_photoSlots.length < 4)
                        OutlinedButton.icon(
                          icon: const Icon(Icons.add_photo_alternate),
                          label: Text(
                              'Add Another Photo (${_photoSlots.length}/4)'),
                          onPressed: () {
                            setState(() => _photoSlots.add(_PhotoSlot()));
                          },
                        ),

                      if (_isOffice) ...[
                        const SizedBox(height: 20),
                        _sectionHeader(
                          '4. Office Staff Section (Columns Q–AN)',
                          Icons.admin_panel_settings,
                        ),
                        DropdownButtonFormField<String>(
                          initialValue: _masterCatSlCtrl.text.isEmpty &&
                                  _selectedMasterCat.isEmpty
                              ? null
                              : (masterCategories.contains(_selectedMasterCat)
                                  ? _selectedMasterCat
                                  : null),
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Master Category (4) (W)',
                            border: OutlineInputBorder(),
                          ),
                          items: masterCategories
                              .map((c) => DropdownMenuItem(
                                  value: c,
                                  child: Text(c,
                                      overflow: TextOverflow.ellipsis)))
                              .toList(),
                          onChanged: (val) {
                            if (val == null) return;
                            setState(() {
                              _selectedMasterCat = val;
                              _selectedSubCat = '';
                              _selectedWorkName = '';
                              final match = kVbgWorks
                                  .firstWhere((w) => w.masterCategory == val);
                              _masterCatSlCtrl.text = match.masterCategorySl;
                            });
                          },
                        ),
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String>(
                          initialValue: subCategories.contains(_selectedSubCat)
                              ? _selectedSubCat
                              : null,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Sub Category (29) (X)',
                            border: OutlineInputBorder(),
                          ),
                          items: subCategories
                              .map((s) => DropdownMenuItem(
                                  value: s,
                                  child: Text(s,
                                      overflow: TextOverflow.ellipsis)))
                              .toList(),
                          onChanged: (val) {
                            if (val == null) return;
                            setState(() {
                              _selectedSubCat = val;
                              _selectedWorkName = '';
                            });
                          },
                        ),
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String>(
                          initialValue: works
                                  .any((w) => w.workName == _selectedWorkName)
                              ? _selectedWorkName
                              : null,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Work (318) (Y)',
                            border: OutlineInputBorder(),
                          ),
                          items: works
                              .map((w) => DropdownMenuItem(
                                  value: w.workName,
                                  child: Text('${w.slNo}. ${w.workName}',
                                      overflow: TextOverflow.ellipsis)))
                              .toList(),
                          onChanged: (val) {
                            if (val == null) return;
                            final item =
                                works.firstWhere((w) => w.workName == val);
                            setState(() {
                              _selectedWorkName = val;
                              _selectedMasterCat = item.masterCategory;
                              _selectedSubCat = item.subCategory;
                              _masterCatSlCtrl.text = item.masterCategorySl;
                              _ibsCommunity = item.type;
                            });
                          },
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: ['IBS', 'Community', '']
                                        .contains(_ibsCommunity)
                                    ? _ibsCommunity
                                    : '',
                                decoration: const InputDecoration(
                                  labelText: 'IBS/Community (Q)',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                                items: const [
                                  DropdownMenuItem(value: '', child: Text('-')),
                                  DropdownMenuItem(
                                      value: 'Community',
                                      child: Text('Community')),
                                  DropdownMenuItem(
                                      value: 'IBS', child: Text('IBS')),
                                ],
                                onChanged: (v) {
                                  if (v != null) {
                                    setState(() => _ibsCommunity = v);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _field(
                                  _masterCatSlCtrl, 'Master Cat Sl. (V)'),
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            Expanded(child: _field(_jcFlagCtrl, 'JC Flag (R)')),
                            const SizedBox(width: 8),
                            Expanded(
                                child: _field(
                                    _ibsJcNoCtrl, 'IBS Job Card No. (S)')),
                          ],
                        ),
                        Row(
                          children: [
                            Expanded(
                                child: _field(_nameFlagCtrl, 'Name Flag (T)')),
                            const SizedBox(width: 8),
                            Expanded(
                                child: _field(
                                    _ibsHolderCtrl, 'IBS holder Name (U)')),
                          ],
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: _isConvergence,
                                decoration: const InputDecoration(
                                  labelText: 'Is Convergence (Z)',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                                items: const [
                                  DropdownMenuItem(value: 'N', child: Text('N')),
                                  DropdownMenuItem(value: 'Y', child: Text('Y')),
                                ],
                                onChanged: (v) {
                                  if (v != null) {
                                    setState(() => _isConvergence = v);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                                child: _field(
                                    _convDeptCtrl, 'Convergence Dept (AA)')),
                          ],
                        ),
                        Row(
                          children: [
                            Expanded(
                                child: _field(
                                    _convTypeCtrl, 'Convergence Type (AB)')),
                            const SizedBox(width: 8),
                            Expanded(
                                child: _field(
                                    _convAmountCtrl, 'Convergence Amt (AC)')),
                          ],
                        ),
                        Row(
                          children: [
                            Expanded(
                                child: _field(_estPdCtrl, 'Est. PD (AD)',
                                    type: TextInputType.number)),
                            const SizedBox(width: 8),
                            Expanded(
                                child: _field(_estWageCtrl, 'Est. Wage Lakh (AE)',
                                    type: TextInputType.number,
                                    onChanged: _recalcTotalCost)),
                          ],
                        ),
                        Row(
                          children: [
                            Expanded(
                                child: _field(
                                    _estMatCtrl, 'Est. Mat Cost Lakh (AF)',
                                    type: TextInputType.number,
                                    onChanged: _recalcTotalCost)),
                            const SizedBox(width: 8),
                            Expanded(
                                child: _field(
                                    _totalCostCtrl, 'Total Cost Lakh (AG)',
                                    type: TextInputType.number)),
                          ],
                        ),
                        _field(_outputCtrl, 'Output / Asset Created (AH)'),
                        _field(_inspectedByCtrl,
                            'Worksite Inspected by (Name, Desig) (AI)'),
                        _field(_verifiedByCtrl,
                            'Verified by Block/Dist Engineer (AJ)'),
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: _tangibleAsset,
                                decoration: const InputDecoration(
                                  labelText: 'Tangible Asset? (AK)',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                                items: const [
                                  DropdownMenuItem(
                                      value: 'YES', child: Text('YES')),
                                  DropdownMenuItem(
                                      value: 'NO', child: Text('NO')),
                                ],
                                onChanged: (v) {
                                  if (v != null) {
                                    setState(() => _tangibleAsset = v);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                                child: _field(_familiesCtrl,
                                    'Families Benefited (AL)',
                                    type: TextInputType.number)),
                          ],
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: _isGovtLand,
                                decoration: const InputDecoration(
                                  labelText: 'Govt. Land? (AM)',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                                items: const [
                                  DropdownMenuItem(
                                      value: 'YES', child: Text('YES')),
                                  DropdownMenuItem(
                                      value: 'NO', child: Text('NO')),
                                ],
                                onChanged: (v) {
                                  if (v != null) {
                                    setState(() => _isGovtLand = v);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: _anyLitigation,
                                decoration: const InputDecoration(
                                  labelText: 'Any Litigation? (AN)',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                                items: const [
                                  DropdownMenuItem(
                                      value: 'NO', child: Text('NO')),
                                  DropdownMenuItem(
                                      value: 'YES', child: Text('YES')),
                                ],
                                onChanged: (v) {
                                  if (v != null) {
                                    setState(() => _anyLitigation = v);
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                      ],

                      const SizedBox(height: 18),
                      SizedBox(
                        height: 50,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: saffronPrimary,
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.save),
                          label: Text(
                            _saving ? 'SAVING...' : 'SAVE SCHEME ENTRY',
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                          onPressed: _saving ? null : _saveEntry,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (_isOffice)
                        Row(
                          children: [
                            Expanded(
                              child: SizedBox(
                                height: 48,
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.green.shade700,
                                    foregroundColor: Colors.white,
                                  ),
                                  icon: const Icon(Icons.table_view),
                                  label: const Text('DOWNLOAD EXCEL (A–BB)'),
                                  onPressed: _exporting ? null : _exportExcel,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: SizedBox(
                                height: 48,
                                child: OutlinedButton.icon(
                                  icon: const Icon(Icons.picture_as_pdf),
                                  label: const Text('DOWNLOAD PDF'),
                                  onPressed: _exporting ? null : _exportPdf,
                                ),
                              ),
                            ),
                          ],
                        )
                      else
                        SizedBox(
                          height: 48,
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.picture_as_pdf),
                            label: Text(_exporting
                                ? 'GENERATING PDF...'
                                : 'DOWNLOAD SCHEME PDF'),
                            onPressed: _exporting ? null : _exportPdf,
                          ),
                        ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _sectionHeader(String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.orange.shade50,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.orange.shade200),
        ),
        child: Row(
          children: [
            Icon(icon, color: const Color(0xFFE65100), size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14.5,
                  color: Color(0xFF8D2300),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
