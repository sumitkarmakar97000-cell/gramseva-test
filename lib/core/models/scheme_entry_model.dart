import 'package:cloud_firestore/cloud_firestore.dart';

class SchemePhotoItem {
  final int index;
  final String lat;
  final String lng;
  final String base64Jpg;

  const SchemePhotoItem({
    required this.index,
    this.lat = '',
    this.lng = '',
    required this.base64Jpg,
  });

  factory SchemePhotoItem.fromMap(Map<String, dynamic> map, int fallbackIndex) {
    return SchemePhotoItem(
      index: (map['index'] is num)
          ? (map['index'] as num).toInt()
          : fallbackIndex,
      lat: (map['lat'] ?? '').toString(),
      lng: (map['lng'] ?? '').toString(),
      base64Jpg: (map['base64Jpg'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'index': index,
      'lat': lat.trim(),
      'lng': lng.trim(),
      'base64Jpg': base64Jpg,
    };
  }
}

class SchemeEntryModel {
  final String id;

  // Columns A - P (User + Office) — Note: L (toFlag) is hidden from regular users
  final String districtName; // A
  final String blockName; // B
  final String gpName; // C
  final String sansadNo; // D
  final String schemeSerialNo; // E
  final String schemeName; // F
  final String prioritySlNo; // G
  final String locationVillage; // H
  final String atFlag; // I
  final String fromFlag; // J
  final String startLocation; // K
  final String toFlag; // L (hidden for regular users)
  final String endLocation; // M
  final String jlNo; // N
  final String khatianNo; // O
  final String plotNo; // P

  // Columns Q - AN (Office Staff & GP Admin ONLY)
  final String ibsCommunity; // Q
  final String jcFlag; // R
  final String ibsJobCardNo; // S
  final String nameFlag; // T
  final String ibsHolderName; // U
  final String masterCategorySlNo; // V
  final String masterCategory; // W
  final String subCategory; // X
  final String workName; // Y
  final String isConvergence; // Z (Y/N)
  final String convergenceDept; // AA
  final String convergenceType; // AB
  final String convergenceAmount; // AC
  final String estimatedPd; // AD
  final String estimatedWage; // AE
  final String estimatedMaterialCost; // AF
  final String totalSchemeCost; // AG
  final String outputGenerated; // AH
  final String inspectedBy; // AI
  final String verifiedBy; // AJ
  final String tangibleVisibleAsset; // AK
  final String livelihoodFamilies; // AL
  final String isGovtLand; // AM
  final String anyLitigation; // AN

  // Columns AO - AV (4 Lat/Long pairs linked to 1-4 photos)
  final String lat1; // AO
  final String long1; // AP
  final String lat2; // AQ
  final String long2; // AR
  final String lat3; // AS
  final String long3; // AT
  final String lat4; // AU
  final String long4; // AV

  // Columns AW - BB (Dimensions in Meters)
  final String existingLength; // AW
  final String existingWidth; // AX
  final String existingHeight; // AY
  final String proposedLength; // AZ
  final String proposedWidth; // BA
  final String proposedHeight; // BB

  // Meta
  final int photoCount;
  final String status; // 'submitted_by_user', 'office_completed', 'approved'
  final String submittedByUid;
  final String submittedByUserId;
  final String submittedByName;
  final String officeUpdatedBy;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const SchemeEntryModel({
    this.id = '',
    this.districtName = '',
    this.blockName = '',
    this.gpName = '',
    this.sansadNo = '',
    this.schemeSerialNo = '',
    this.schemeName = '',
    this.prioritySlNo = '',
    this.locationVillage = '',
    this.atFlag = '',
    this.fromFlag = '',
    this.startLocation = '',
    this.toFlag = 'to',
    this.endLocation = '',
    this.jlNo = '',
    this.khatianNo = '',
    this.plotNo = '',
    this.ibsCommunity = '',
    this.jcFlag = '',
    this.ibsJobCardNo = '',
    this.nameFlag = '',
    this.ibsHolderName = '',
    this.masterCategorySlNo = '',
    this.masterCategory = '',
    this.subCategory = '',
    this.workName = '',
    this.isConvergence = 'N',
    this.convergenceDept = '',
    this.convergenceType = '',
    this.convergenceAmount = '',
    this.estimatedPd = '0',
    this.estimatedWage = '0',
    this.estimatedMaterialCost = '0',
    this.totalSchemeCost = '0',
    this.outputGenerated = '',
    this.inspectedBy = '',
    this.verifiedBy = '',
    this.tangibleVisibleAsset = '',
    this.livelihoodFamilies = '',
    this.isGovtLand = '',
    this.anyLitigation = '',
    this.lat1 = '',
    this.long1 = '',
    this.lat2 = '',
    this.long2 = '',
    this.lat3 = '',
    this.long3 = '',
    this.lat4 = '',
    this.long4 = '',
    this.existingLength = '',
    this.existingWidth = '',
    this.existingHeight = '',
    this.proposedLength = '',
    this.proposedWidth = '',
    this.proposedHeight = '',
    this.photoCount = 0,
    this.status = 'submitted_by_user',
    required this.submittedByUid,
    required this.submittedByUserId,
    this.submittedByName = '',
    this.officeUpdatedBy = '',
    this.createdAt,
    this.updatedAt,
  });

  factory SchemeEntryModel.fromMap(Map<String, dynamic> m, String docId) {
    String s(String key, [String fallback = '']) =>
        (m[key] ?? fallback).toString();

    return SchemeEntryModel(
      id: docId,
      districtName: s('districtName'),
      blockName: s('blockName'),
      gpName: s('gpName'),
      sansadNo: s('sansadNo'),
      schemeSerialNo: s('schemeSerialNo'),
      schemeName: s('schemeName'),
      prioritySlNo: s('prioritySlNo'),
      locationVillage: s('locationVillage'),
      atFlag: s('atFlag'),
      fromFlag: s('fromFlag'),
      startLocation: s('startLocation'),
      toFlag: s('toFlag', 'to'),
      endLocation: s('endLocation'),
      jlNo: s('jlNo'),
      khatianNo: s('khatianNo'),
      plotNo: s('plotNo'),
      ibsCommunity: s('ibsCommunity'),
      jcFlag: s('jcFlag'),
      ibsJobCardNo: s('ibsJobCardNo'),
      nameFlag: s('nameFlag'),
      ibsHolderName: s('ibsHolderName'),
      masterCategorySlNo: s('masterCategorySlNo'),
      masterCategory: s('masterCategory'),
      subCategory: s('subCategory'),
      workName: s('workName'),
      isConvergence: s('isConvergence', 'N'),
      convergenceDept: s('convergenceDept'),
      convergenceType: s('convergenceType'),
      convergenceAmount: s('convergenceAmount'),
      estimatedPd: s('estimatedPd', '0'),
      estimatedWage: s('estimatedWage', '0'),
      estimatedMaterialCost: s('estimatedMaterialCost', '0'),
      totalSchemeCost: s('totalSchemeCost', '0'),
      outputGenerated: s('outputGenerated'),
      inspectedBy: s('inspectedBy'),
      verifiedBy: s('verifiedBy'),
      tangibleVisibleAsset: s('tangibleVisibleAsset'),
      livelihoodFamilies: s('livelihoodFamilies'),
      isGovtLand: s('isGovtLand'),
      anyLitigation: s('anyLitigation'),
      lat1: s('lat1'),
      long1: s('long1'),
      lat2: s('lat2'),
      long2: s('long2'),
      lat3: s('lat3'),
      long3: s('long3'),
      lat4: s('lat4'),
      long4: s('long4'),
      existingLength: s('existingLength'),
      existingWidth: s('existingWidth'),
      existingHeight: s('existingHeight'),
      proposedLength: s('proposedLength'),
      proposedWidth: s('proposedWidth'),
      proposedHeight: s('proposedHeight'),
      photoCount: m['photoCount'] is num
          ? (m['photoCount'] as num).toInt()
          : int.tryParse(s('photoCount', '0')) ?? 0,
      status: s('status', 'submitted_by_user'),
      submittedByUid: s('submittedByUid'),
      submittedByUserId: s('submittedByUserId'),
      submittedByName: s('submittedByName'),
      officeUpdatedBy: s('officeUpdatedBy'),
      createdAt: (m['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (m['updatedAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toMap({bool isNew = false}) {
    return {
      'districtName': districtName.trim(),
      'blockName': blockName.trim(),
      'gpName': gpName.trim(),
      'sansadNo': sansadNo.trim(),
      'schemeSerialNo': schemeSerialNo.trim(),
      'schemeName': schemeName.trim(),
      'prioritySlNo': prioritySlNo.trim(),
      'locationVillage': locationVillage.trim(),
      'atFlag': atFlag.trim(),
      'fromFlag': fromFlag.trim(),
      'startLocation': startLocation.trim(),
      'toFlag': toFlag.trim(),
      'endLocation': endLocation.trim(),
      'jlNo': jlNo.trim(),
      'khatianNo': khatianNo.trim(),
      'plotNo': plotNo.trim(),
      'ibsCommunity': ibsCommunity.trim(),
      'jcFlag': jcFlag.trim(),
      'ibsJobCardNo': ibsJobCardNo.trim(),
      'nameFlag': nameFlag.trim(),
      'ibsHolderName': ibsHolderName.trim(),
      'masterCategorySlNo': masterCategorySlNo.trim(),
      'masterCategory': masterCategory.trim(),
      'subCategory': subCategory.trim(),
      'workName': workName.trim(),
      'isConvergence': isConvergence.trim(),
      'convergenceDept': convergenceDept.trim(),
      'convergenceType': convergenceType.trim(),
      'convergenceAmount': convergenceAmount.trim(),
      'estimatedPd': estimatedPd.trim(),
      'estimatedWage': estimatedWage.trim(),
      'estimatedMaterialCost': estimatedMaterialCost.trim(),
      'totalSchemeCost': totalSchemeCost.trim(),
      'outputGenerated': outputGenerated.trim(),
      'inspectedBy': inspectedBy.trim(),
      'verifiedBy': verifiedBy.trim(),
      'tangibleVisibleAsset': tangibleVisibleAsset.trim(),
      'livelihoodFamilies': livelihoodFamilies.trim(),
      'isGovtLand': isGovtLand.trim(),
      'anyLitigation': anyLitigation.trim(),
      'lat1': lat1.trim(),
      'long1': long1.trim(),
      'lat2': lat2.trim(),
      'long2': long2.trim(),
      'lat3': lat3.trim(),
      'long3': long3.trim(),
      'lat4': lat4.trim(),
      'long4': long4.trim(),
      'existingLength': existingLength.trim(),
      'existingWidth': existingWidth.trim(),
      'existingHeight': existingHeight.trim(),
      'proposedLength': proposedLength.trim(),
      'proposedWidth': proposedWidth.trim(),
      'proposedHeight': proposedHeight.trim(),
      'photoCount': photoCount,
      'status': status,
      'submittedByUid': submittedByUid,
      'submittedByUserId': submittedByUserId,
      'submittedByName': submittedByName,
      'officeUpdatedBy': officeUpdatedBy,
      if (isNew) 'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }
}
