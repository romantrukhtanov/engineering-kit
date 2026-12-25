import { useState } from "react";

export function Counter({ enabled }: { enabled: boolean }) {
  const [count] = useState(0);
  if (!enabled) {
    return null;
  }
  return <output>{count}</output>;
}
