import onnxruntime as ort, numpy as np,sys
model=ort.InferenceSession("render/full.onnx",providers=["CPUExecutionProvider"])
rgb=np.frombuffer(sys.stdin.buffer.read(),dtype='uint8').reshape((518,518,3))
inputs=((rgb/255.-[.485,.456,.406])/[.229,.224,.225]).astype('float32').transpose(2,0,1)[None]
out=model.run(None,{'pixel_values': inputs})[0][0]
print(np.percentile(out,[0,1,25,50,75,96,99,100]))
out.clip(0,None).astype('<f4').tofile('render/full.raw')
for row in out[::17,::8]:
 print(''.join(' .;-+!oO0#@'[int(x*10)] for x in ((row-out.min())/(out.max()-out.min()))))

