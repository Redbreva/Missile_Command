// What the shared browser test (BBCGameKit/Web/test.mjs) needs to know about this game.
export default {
  // How far the crosshair must have moved, in the game's units.
  stepRight: 100, mouseRight: 300, stickRight: 100,
  // The folder its scores are kept in, which has no space.
  saves: 'MissileCommand',
  // Something for the first shot to hit.
  beforeFiring: 'webGame.game.test_set(2, 0)',
  // Each of these must use one of a battery's interceptors: name, key, and which number to look at.
  numberKeys: [['1 fires the left battery', 'Digit1', '1', 8], ['2 fires the centre battery and does not pause', 'Digit2', '2', 9],
    ['3 fires the right battery', 'Digit3', '3', 10]],
  // Before the cities are left to their fate, so that the game asks for initials.
  goodScore: 'webGame.game.test_set(0, 6000); webGame.game.test_set(1, 0)',
  // Every frame of the forty minutes: smart bombs and later waves now and then; the cities are lost and new games begin by themselves.
  keepGoing: `if (g.test_state(4) === 1) {
    if (i % 1500 === 700) g.test_set(4, 0);
    if (i % 600 === 300) g.test_set(3, 3);
  }`,
};
