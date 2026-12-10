/// Filter options for asset media kind in the Asset Library.
enum AssetKindFilter {
  all('All'),
  images('Images'),
  videos('Videos'),
  audio('Audio');

  const AssetKindFilter(this.label);

  final String label;
}
