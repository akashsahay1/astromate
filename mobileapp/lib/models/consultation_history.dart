class ConsultationHistory {
  final String id;
  final String astrologerId;
  final String astrologerName;
  final String? astrologerImage;
  final String? clientPhone;
  final String? clientEmail;
  final ConsultationType type;
  final String duration;
  final double amount;
  final DateTime createdAt;
  final ConsultationStatus status;
  final double? rating;
  final String? review;

  ConsultationHistory({
    required this.id,
    required this.astrologerId,
    required this.astrologerName,
    this.astrologerImage,
    this.clientPhone,
    this.clientEmail,
    required this.type,
    required this.duration,
    required this.amount,
    required this.createdAt,
    required this.status,
    this.rating,
    this.review,
  });

  factory ConsultationHistory.fromJson(Map<String, dynamic> json) {
    return ConsultationHistory(
      // Lenient: one odd row must not throw and empty the whole history
      id: '${json['session_id'] ?? json['id'] ?? ''}',
      astrologerId: '${json['astrologer_user_id'] ?? json['astrologer_id'] ?? json['astrologerId'] ?? ''}',
      astrologerName: '${json['astrologer_name'] ?? json['astrologerName'] ?? ''}',
      astrologerImage: json['astrologer_image'] ?? json['astrologerImage'],
      clientPhone: json['client_phone'] ?? json['clientPhone'],
      clientEmail: json['client_email'] ?? json['clientEmail'],
      type: _parseConsultationType('${json['type'] ?? ''}'),
      duration: '${json['duration'] ?? ''}',
      amount: num.tryParse('${json['amount'] ?? 0}')?.toDouble() ?? 0,
      createdAt: DateTime.tryParse('${json['created_at'] ?? json['createdAt'] ?? ''}')?.toLocal() ?? DateTime.now(),
      status: _parseConsultationStatus('${json['status'] ?? ''}'),
      rating: num.tryParse('${json['rating']}')?.toDouble(),
      review: json['review'],
    );
  }

  static ConsultationType _parseConsultationType(String type) {
    switch (type.toLowerCase()) {
      case 'call':
      case 'voice':
      case 'voice_call':
        return ConsultationType.call;
      case 'chat':
      case 'text':
        return ConsultationType.chat;
      case 'video':
      case 'video_call': // the astrologer list sends voice_call / video_call
        return ConsultationType.video;
      default:
        return ConsultationType.call;
    }
  }

  static ConsultationStatus _parseConsultationStatus(String status) {
    switch (status.toLowerCase()) {
      case 'completed':
      case 'finished':
        return ConsultationStatus.completed;
      case 'cancelled':
      case 'canceled':
      case 'missed':
      case 'rejected':
        return ConsultationStatus.cancelled;
      case 'pending':
      case 'ongoing':
      case 'active':
      case 'connected':
        return ConsultationStatus.pending;
      default:
        return ConsultationStatus.completed;
    }
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'astrologer_id': astrologerId,
      'astrologer_name': astrologerName,
      'astrologer_image': astrologerImage,
      'client_phone': clientPhone,
      'client_email': clientEmail,
      'type': type.name,
      'duration': duration,
      'amount': amount,
      'created_at': createdAt.toIso8601String(),
      'status': status.name,
      'rating': rating,
      'review': review,
    };
  }
}

enum ConsultationType { call, chat, video }
enum ConsultationStatus { completed, cancelled, pending }