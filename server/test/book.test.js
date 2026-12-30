const { test } = require('node:test');
const assert = require('node:assert/strict');
const Book = require('../models/Book');

for (const [currentPage, expected] of [[0, 0], [1, 33], [3, 100], [4, 100]]) {
  test(`reading ${currentPage} of 3 pages displays ${expected}%`, () => {
    const book = new Book({ currentPage, totalPages: 3 });
    assert.equal(book.progressPercent, expected);
  });
}
