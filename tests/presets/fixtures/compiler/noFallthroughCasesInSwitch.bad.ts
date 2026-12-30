export function countEntries(size: number) {
  switch (size) {
    case 1:
      size += 1;
    case 2:
      return size;
  }
  return 0;
}
