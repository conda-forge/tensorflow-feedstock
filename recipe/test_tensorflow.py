import tensorflow as tf
hello = tf.constant('Hello, TensorFlow!')
a = tf.constant(10)
b = tf.constant(32)
a + b

mnist = tf.keras.datasets.mnist

(x_train, y_train), (x_test, y_test) = mnist.load_data()
x_train, x_test = x_train / 255.0, x_test / 255.0

model = tf.keras.models.Sequential([
  tf.keras.layers.Flatten(input_shape=(28, 28)),
  tf.keras.layers.Dense(128, activation='relu'),
  tf.keras.layers.Dropout(0.2),
  tf.keras.layers.Dense(10, activation='softmax')
])

# XLA JIT compiles through MLIR. On macOS it crashed when the package paired
# the wheel's libtensorflow_framework with the pass-2 libtensorflow_cc, which
# has a copy of MLIR of its own (see build_pkg.sh).
@tf.function(jit_compile=True)
def scaled_argmax(x):
    return tf.math.argmax(x * 2.0 + 1.0, axis=1)

assert scaled_argmax(tf.constant([[1.0, 3.0, 2.0]])).numpy().tolist() == [1]

