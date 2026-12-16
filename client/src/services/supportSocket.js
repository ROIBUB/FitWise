import { io } from 'socket.io-client';

const supportSocket = io('/support', {
  autoConnect: false,
  // read on every (re)connect so it always matches the logged-in user
  auth: (cb) => cb({ token: JSON.parse(localStorage.getItem('user') || '{}').token }),
});

export default supportSocket;
