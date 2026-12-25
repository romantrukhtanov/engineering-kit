export function sign(count: number) {
  return count < 0 ? "negative" : count > 0 ? "positive" : "zero";
}
