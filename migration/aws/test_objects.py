import io
import unittest
from objects import transfer


class Store(dict):
    def get_paginator(self, name):
        return self

    def paginate(self, **kwargs):
        yield {}
        for k, v in self.items():
            yield {"Contents": [{"Key": k, "Size": len(v), "ETag": "opaque"}]}

    def get_object(self, Key, **kwargs):
        return {"Body": io.BytesIO(self[Key])}

    def put_object(self, Key, Body, IfNoneMatch, **kwargs):
        assert Key not in self and IfNoneMatch == "*"
        self[Key] = Body.read()


class Check(unittest.TestCase):
    def test_copy_and_replay(self):
        src, dst = Store({"문서/a": b"bytes", "zero": b""}), Store()
        self.assertEqual(transfer(src, dst, "src", "test-rehearsal", True)["copied"], 2)
        self.assertEqual(transfer(src, dst, "src", "test-rehearsal", True)["copied"], 0)
        self.assertEqual(src, dst)

    def test_corruption(self):
        with self.assertRaises(ValueError):
            transfer(Store(a=b"a"), Store(a=b"b"), "src", "test-rehearsal", True)

    def test_no_implicit_write(self):
        dst = Store()
        with self.assertRaises(ValueError):
            transfer(Store(a=b"a"), dst, "src", "test-rehearsal")
        self.assertFalse(dst)

    def test_unexpected_object(self):
        with self.assertRaises(ValueError):
            transfer(Store(a=b"a"), Store(b=b"b"), "src", "test-rehearsal", True)


if __name__ == "__main__":
    unittest.main()
