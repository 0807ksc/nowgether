# 나우게더 Spring Boot 서버

Java 17과 Spring Boot 4.2.1을 사용한다. 프로젝트 루트에서 아래 명령으로 실행한다. IntelliJ IDEA에서는 `server`를 Gradle 프로젝트로 열고 Gradle JVM을 JDK 17로 지정한 뒤 `NowgetherApplication`을 실행한다.

```sh
cd server
./gradlew bootRun
```

| 확인 항목 | 로컬 주소 |
| --- | --- |
| Swagger UI | [http://127.0.0.1:54803/swagger-ui.html](http://127.0.0.1:54803/swagger-ui.html) |
| OpenAPI JSON | [http://127.0.0.1:54803/v3/api-docs](http://127.0.0.1:54803/v3/api-docs) |
| OpenAPI YAML | [http://127.0.0.1:54803/v3/api-docs.yaml](http://127.0.0.1:54803/v3/api-docs.yaml) |

Swagger UI에서 **GET /health → Try it out → Execute**를 누른다. HTTP 200과 `{"ok":true}`가 반환된다. Spring Boot의 API 문서는 실행 중인 Java 컨트롤러에서 생성된다.

실행 가능한 JAR는 `./gradlew bootJar`로 생성한다. 서버는 기본적으로 루프백 주소에서 실행된다. 같은 포트를 쓰는 [FastAPI 파일럿](../api/README.md)과 동시에 실행할 때는 Spring Boot 서버를 `SERVER_PORT=54804 ./gradlew bootRun`으로 실행하고 위 주소의 포트를 54804로 바꾼다.
