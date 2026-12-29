/// A file attached to a record (`ir.attachment`).
class AttachmentItem {
  final int id;
  final String name;
  final String mimetype;
  final int fileSize;
  final String createDate;

  const AttachmentItem({
    required this.id,
    required this.name,
    required this.mimetype,
    required this.fileSize,
    required this.createDate,
  });

  bool get isImage => mimetype.startsWith('image/');

  factory AttachmentItem.fromJson(Map<String, dynamic> json) {
    return AttachmentItem(
      id: json['id'] ?? 0,
      name: json['name']?.toString() ?? 'Untitled',
      mimetype: json['mimetype']?.toString() ?? 'application/octet-stream',
      fileSize: (json['file_size'] as num?)?.toInt() ?? 0,
      createDate: json['create_date']?.toString() ?? '',
    );
  }
}
