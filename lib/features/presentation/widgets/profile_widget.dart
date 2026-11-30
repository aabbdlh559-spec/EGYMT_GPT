

import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

Widget profileWidget({String? imageUrl, File? image, int? avatarIndex}){
  print("image value $image");
  if (image==null){
    if (imageUrl==null)
      return Image.asset(
        avatarIndex != null && avatarIndex >= 1 && avatarIndex <= 12
            ? 'assets/avatars/avatar_${avatarIndex.toString().padLeft(2, '0')}.png'
            : 'assets/profile_default.png',
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Image.asset('assets/profile_default.png', fit: BoxFit.cover),
      );
    else
      return CachedNetworkImage(
        imageUrl: "$imageUrl",
        fit: BoxFit.cover,
        progressIndicatorBuilder: (context, url, downloadProgress) =>
            SizedBox(height: 50,width: 50,child: Container(margin: EdgeInsets.all(20),child: CircularProgressIndicator())),
        errorWidget: (context, url, error) => Image.asset(
          avatarIndex != null && avatarIndex >= 1 && avatarIndex <= 12
              ? 'assets/avatars/avatar_${avatarIndex.toString().padLeft(2, '0')}.png'
              : 'assets/profile_default.png',
          fit: BoxFit.cover,
        ),
      );
  }else{
    return Image.file(image,fit: BoxFit.cover,);
  }
}