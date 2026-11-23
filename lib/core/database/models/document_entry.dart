import 'dart:convert';

/// Document type enumeration per PRD section 3.1
enum DocType {
  labReport('LAB_REPORT'),
  prescription('PRESCRIPTION'),
  dischargeSummary('DISCHARGE_SUMMARY'),
  imaging('IMAGING'),
  other('OTHER');

  final String value;
  const DocType(this.value);

  static DocType fromString(String val) {
    return DocType.values.firstWhere(
      (e) => e.value == val,
      orElse: () => DocType.other,
    );
  }
}

/// Document processing status per PRD section 3.1
enum ProcessingStatus {
  queued('QUEUED'),
  scanning('SCANNING'),
  extracting('EXTRACTING'),
  needsReview('NEEDS_REVIEW'),
  verified('VERIFIED'),
  failed('FAILED');

  final String value;
  const ProcessingStatus(this.value);

  static ProcessingStatus fromString(String val) {
    return ProcessingStatus.values.firstWhere(
      (e) => e.value == val,
      orElse: () => ProcessingStatus.queued,
    );
  }
}

/// Normalized document record stored in encrypted SQLite database
class DocumentEntry {
  final String id;
  final String title;
  final DocType docType;
  final String encryptedFilePath;
  final String mimeType;
  final int pageCount;
  final String? providerName;
  final int? reportDate;
  final int importedAt;
  final ProcessingStatus processingStatus;
  final String? errorMessage;

  DocumentEntry({
    required this.id,
    required this.title,
    required this.docType,
    required this.encryptedFilePath,
    required this.mimeType,
    this.pageCount = 1,
    this.providerName,
    this.reportDate,
    required this.importedAt,
    required this.processingStatus,
    this.errorMessage,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'doc_type': docType.value,
      'encrypted_file_path': encryptedFilePath,
      'mime_type': mimeType,
      'page_count': pageCount,
      'provider_name': providerName,
      'report_date': reportDate,
      'imported_at': importedAt,
      'processing_status': processingStatus.value,
      'error_message': errorMessage,
    };
  }

  factory DocumentEntry.fromMap(Map<String, dynamic> map) {
    return DocumentEntry(
      id: map['id'] as String,
      title: map['title'] as String,
      docType: DocType.fromString(map['doc_type'] as String),
      encryptedFilePath: map['encrypted_file_path'] as String,
      mimeType: map['mime_type'] as String,
      pageCount: map['page_count'] as int? ?? 1,
      providerName: map['provider_name'] as String?,
      reportDate: map['report_date'] as int?,
      importedAt: map['imported_at'] as int,
      processingStatus: ProcessingStatus.fromString(
        map['processing_status'] as String,
      ),
      errorMessage: map['error_message'] as String?,
    );
  }

  DocumentEntry copyWith({
    String? title,
    DocType? docType,
    String? providerName,
    int? reportDate,
    ProcessingStatus? processingStatus,
    String? errorMessage,
  }) {
    return DocumentEntry(
      id: id,
      title: title ?? this.title,
      docType: docType ?? this.docType,
      encryptedFilePath: encryptedFilePath,
      mimeType: mimeType,
      pageCount: pageCount,
      providerName: providerName ?? this.providerName,
      reportDate: reportDate ?? this.reportDate,
      importedAt: importedAt,
      processingStatus: processingStatus ?? this.processingStatus,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }

  String toJson() => jsonEncode(toMap());
  factory DocumentEntry.fromJson(String source) =>
      DocumentEntry.fromMap(jsonDecode(source) as Map<String, dynamic>);
}
