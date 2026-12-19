# 나우게더 데모 렌더링

[미리보기](../../poc/moments.html)에는 완성된 영상과 깊이 데이터가 포함되어 있다. 아래 단계는 결과를 다시 만들 때만 필요하다. 두 예시의 좌표와 윤곽에 맞춰 작성했다. 다른 사진에는 그대로 적용할 수 없다.

프로젝트 루트에서 실행한다. 테스트 환경은 macOS arm64, clang++, FFmpeg, Node.js, Python 3.10, numpy 2.2.6과 onnxruntime 1.23.2다. [Depth Anything V2 Small](https://huggingface.co/onnx-community/depth-anything-v2-small/blob/main/onnx/model.onnx)의 ONNX 원본을 별도로 준비한다. 사용한 모델 SHA-256은 `afb6a5c28f3b6bf1618c6e43f02073ef9dfdc70e937502d51603e57b0a1df10c`다. 영상과 입력 사진은 네트워크로 전송하지 않는다.

```bash
bash tools/moments/render.sh /absolute/path/to/model.onnx
```

명령은 임시 폴더에 결과물을 만들고 경로를 출력한다. 피드에서 확인하려면 결과 중 breeze.mp4, ballpark.depth, ballpark.mp4를 poc/assets/moments에 넣는다. 웹 서버 루트를 poc로 지정한다. 배포 전에는 별도 사용 권한과 개인 정보 노출 여부를 확인한다.
