#include <stdio.h>
#include <stdint.h>

// UTF-16 (SceWChar16, 系统输入法缓冲) -> UTF-8 (Lua 字符串)
// 原实现是 (*(src++)) & 0xFF，中文等非 Latin-1 字符高字节被丢弃。
void utf2ascii(char* dst, uint16_t* src){
	if(!src || !dst)return;
	while(*src){
		uint32_t cp = *src++;
		if(cp >= 0xD800 && cp <= 0xDBFF && *src >= 0xDC00 && *src <= 0xDFFF){
			cp = 0x10000 + ((cp - 0xD800) << 10) + (*src++ - 0xDC00);
		}
		if(cp < 0x80){
			*(dst++) = (char)cp;
		} else if(cp < 0x800){
			*(dst++) = (char)(0xC0 | (cp >> 6));
			*(dst++) = (char)(0x80 | (cp & 0x3F));
		} else if(cp < 0x10000){
			*(dst++) = (char)(0xE0 | (cp >> 12));
			*(dst++) = (char)(0x80 | ((cp >> 6) & 0x3F));
			*(dst++) = (char)(0x80 | (cp & 0x3F));
		} else {
			*(dst++) = (char)(0xF0 | (cp >> 18));
			*(dst++) = (char)(0x80 | ((cp >> 12) & 0x3F));
			*(dst++) = (char)(0x80 | ((cp >> 6) & 0x3F));
			*(dst++) = (char)(0x80 | (cp & 0x3F));
		}
	}
	*dst = 0x00;
}

// UTF-8 (Lua 字符串) -> UTF-16 (SceWChar16, 系统输入法初始值/标题)
// 原实现是 (*(src++)) 零扩展，UTF-8 中文字节被拆成 Latin-1 乱码。
void ascii2utf(uint16_t* dst, char* src){
	if(!src || !dst)return;
	unsigned char* p = (unsigned char*)src;
	while(*p){
		uint32_t cp;
		unsigned char c = *(p++);
		if(c < 0x80){
			cp = c;
		} else if((c & 0xE0) == 0xC0 && (*p & 0xC0) == 0x80){
			cp = ((uint32_t)(c & 0x1F) << 6) | (*(p++) & 0x3F);
		} else if((c & 0xF0) == 0xE0 && (*p & 0xC0) == 0x80 && (p[1] & 0xC0) == 0x80){
			cp = ((uint32_t)(c & 0x0F) << 12) | ((uint32_t)(*(p++) & 0x3F) << 6) | (*(p++) & 0x3F);
		} else if((c & 0xF8) == 0xF0 && (*p & 0xC0) == 0x80 && (p[1] & 0xC0) == 0x80 && (p[2] & 0xC0) == 0x80){
			cp = ((uint32_t)(c & 0x07) << 18) | ((uint32_t)(*(p++) & 0x3F) << 12)
				| ((uint32_t)(*(p++) & 0x3F) << 6) | (*(p++) & 0x3F);
		} else {
			cp = 0xFFFD; // 非法字节用替换字符，避免死循环
		}
		if(cp < 0x10000){
			*(dst++) = (uint16_t)cp;
		} else {
			cp -= 0x10000;
			*(dst++) = (uint16_t)(0xD800 + (cp >> 10));
			*(dst++) = (uint16_t)(0xDC00 + (cp & 0x3FF));
		}
	}
	*dst = 0x00;
}
