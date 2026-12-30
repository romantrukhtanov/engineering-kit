import { useState } from "react";

export function Counter({ enabled }: { enabled: boolean }) {
  if (!enabled) {
    return null;
  }
  const [count] = useState(0);
  return <output>{count}</output>;
}
