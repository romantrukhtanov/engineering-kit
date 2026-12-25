export function sign(count: number) {
  if (count < 0) {
    return "negative";
  }
  return count > 0 ? "positive" : "zero";
}
