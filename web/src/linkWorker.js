import { createLink } from './link.js';

const link = createLink({ connect: (url) => new WebSocket(url), tell: (message, transfer) => self.postMessage(message, transfer), now: () => performance.now() });
self.onmessage = ({ data }) => link.take(data);
setInterval(link.tick, 1000);
