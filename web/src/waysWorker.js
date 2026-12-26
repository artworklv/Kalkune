// The worker of `kalkune.ask('waysWorker.js', …)`: see ways/index.js.
import { createWays } from './ways/index.js';

const SLICE = 15;                // ms: between two slices a question gets its answer
const ways = createWays();
let runs = false;
function go() {
  runs = ways.work(SLICE);
  if (runs) setTimeout(go, 0);
}
self.onmessage = ({ data }) => {
  try {
    const bytes = ways.ask(data);
    self.postMessage({ id: data.id, bytes }, [bytes]);
    if (!runs) go();
  } catch (e) {
    self.postMessage({ id: data.id, error: String(e?.message ?? e) });
  }
};
