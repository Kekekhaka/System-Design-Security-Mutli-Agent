# Engineering fundamentals: consistent code, SQL, data structures and testing

The same basics in every project, whoever writes the code.

## Code
- One naming convention per language; names say what a thing is, not how.
- Small functions with one job; validate inputs at the edge; fail loudly, never swallow errors.
- Choose the data structure for the access pattern: dictionary or set for lookups, list for
  order, queue for work, heap for "next smallest". Know the Big-O of the hot path.

## SQL
- Parameterised queries only: string-built SQL is the root of SQL injection.
- Name the columns you select; every table has a primary key; index the columns that
  queries filter and join on; check the plan of any slow query.
- Money as DECIMAL, never FLOAT; timestamps stored in UTC with the zone made explicit.

## Tests
- Every requirement ID maps to a test; a fixed bug gets a failing test first.
- Tests are fast, independent and repeatable; no live network calls in unit tests.

## Further reading (learning references; official documentation wins where they differ)
- freeCodeCamp curriculum: https://www.freecodecamp.org/learn
- W3Schools SQL: https://www.w3schools.com/sql/ and SQL injection:
  https://www.w3schools.com/sql/sql_injection.asp
- W3Schools Python: https://www.w3schools.com/python/
- GeeksforGeeks data structures and algorithms:
  https://www.geeksforgeeks.org/dsa/dsa-tutorial-learn-data-structures-and-algorithms/
- GeeksforGeeks SQL: https://www.geeksforgeeks.org/sql/sql-tutorial/
