out vec4 fragColor;
void main() {
    runEffect(vUV);
    fragColor = gFissionPreparedCell;
}
