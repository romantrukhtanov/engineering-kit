export const title = Promise.resolve("Shelf").catch((failure: unknown) => String(failure));
