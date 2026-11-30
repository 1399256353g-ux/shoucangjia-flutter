// 源码文本类契约测试的共用读法：
//
// Windows CI 检出的是 CRLF。若测试把裸读的内容按 '\n' 切行，或按
// '\nclass ' 找块边界，就会留下 '\r'，导致「本地 LF 绿、Windows 红」。
// 这里统一把 CRLF 归一成 LF 后再交给断言，测试本身不再各自处理行尾。
import 'dart:io';

String readSourceLF(String path) =>
    File(path).readAsStringSync().replaceAll('\r\n', '\n');
