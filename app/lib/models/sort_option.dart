enum SortBy { name, time }

enum SortOrder { ascending, descending }

class SortConfig {
  final SortBy by;
  final SortOrder order;

  const SortConfig({this.by = SortBy.name, this.order = SortOrder.ascending});

  SortConfig copyWith({SortBy? by, SortOrder? order}) {
    return SortConfig(by: by ?? this.by, order: order ?? this.order);
  }

  String get label {
    final byLabel = by == SortBy.name ? 'Name' : 'Time';
    final orderLabel = order == SortOrder.ascending ? 'Asc' : 'Desc';
    return '$byLabel · $orderLabel';
  }
}
