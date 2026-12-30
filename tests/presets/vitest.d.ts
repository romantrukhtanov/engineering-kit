declare module "vitest" {
  export function test(title: string, run: () => void): void;
  export namespace test {
    const only: typeof test;
    const skip: typeof test;
  }
  export function expect(count: number): { toBe(expected: number): void };
}
