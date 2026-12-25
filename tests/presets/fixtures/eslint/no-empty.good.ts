try {
  JSON.parse("null");
} catch (failure) {
  throw new Error("Invalid JSON", { cause: failure });
}
