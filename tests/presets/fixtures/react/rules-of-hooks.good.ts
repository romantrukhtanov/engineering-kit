import { useState } from "react";

export function useCount(enabled: boolean) {
  const [count] = useState(0);
  return enabled ? count : 0;
}
