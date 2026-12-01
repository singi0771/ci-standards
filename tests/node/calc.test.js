'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { add } = require('./calc.js');

test('add', () => {
  assert.equal(add(1, 2), 3);
});
